/**
 * Free slot picker in the appointment dialog. A date picker marks the days on
 * which the stylist has a gap for the length (GET appointments/free?month=),
 * and the Free times select lists the free start times of the chosen day
 * (GET appointments/free?date=). A chosen time sets the start field, which
 * stays hidden unless Other time is picked. The stylist, service and length
 * fields drive the lookup; the appointment being edited keeps its own slot.
 */
App.Components.FreeSlotPicker = (function () {
    const OTHER = 'other';
    const MONTHS_AHEAD = 6;
    const REFRESH_DELAY = 250;

    let picker = null;
    let days = {free: new Set(), full: new Set()};
    let loadedMonth = '';
    let daysRequest = 0;
    let hoursRequest = 0;
    let refreshTimeout = null;

    const $time = () => $('#free-time');
    const $start = () => $('#start-datetime');

    function isoDate(date) {
        return [date.getFullYear(), pad(date.getMonth() + 1), pad(date.getDate())].join('-');
    }

    function pad(number) {
        return String(number).padStart(2, '0');
    }

    // "YYYY-MM-DD" as a local Date: flatpickr reads strings in the display format.
    function localDate(iso) {
        const [year, month, day] = iso.split('-').map(Number);
        return new Date(year, month - 1, day);
    }

    function monthKey(year, monthIndex) {
        return year + '-' + pad(monthIndex + 1);
    }

    function today() {
        const now = new Date();
        return new Date(now.getFullYear(), now.getMonth(), now.getDate());
    }

    // The start field's date and time, or null when empty.
    function currentStart() {
        const date = $start()[0]?._flatpickr?.selectedDates[0];
        return date ? {date: isoDate(date), time: pad(date.getHours()) + ':' + pad(date.getMinutes())} : null;
    }

    function lookupParams(extra) {
        return new URLSearchParams({
            provider_id: $('#select-provider').val() || '',
            service_id: $('#select-service').val() || '',
            duration: $('#appointment-duration').val() || '',
            exclude: $('#free-slot-picker').data('exclude') || '',
            ...extra,
        });
    }

    function fetchFree(extra) {
        if (!$('#select-provider').val() || !$('#appointment-duration').val()) {
            return $.Deferred().reject().promise();
        }

        return $.getJSON(App.Utils.Url.siteUrl('appointments/free?' + lookupParams(extra)));
    }

    function loadDays(year, monthIndex) {
        const key = monthKey(year, monthIndex);
        const request = ++daysRequest;

        return fetchFree({month: key}).then((data) => {
            if (request !== daysRequest) {
                return null;
            }
            days = {free: new Set(data.free), full: new Set(data.full)};
            loadedMonth = key;
            picker.redraw();
            return data;
        });
    }

    function markDay(dObj, dStr, instance, dayElem) {
        const date = dayElem.dateObj;
        const key = isoDate(date);
        dayElem.classList.remove('free-day', 'full-day', 'closed-day');

        if (monthKey(date.getFullYear(), date.getMonth()) !== loadedMonth || date < today()) {
            return;
        }

        if (days.free.has(key)) {
            dayElem.classList.add('free-day');
        } else if (days.full.has(key)) {
            dayElem.classList.add('full-day');
        } else {
            dayElem.classList.add('closed-day');
        }
    }

    function timeLabel(date, hour) {
        return moment(date + ' ' + hour).format(vars('time_format') === 'military' ? 'HH:mm' : 'h:mm a');
    }

    function showStartField(show) {
        $('#start-datetime-field').toggleClass('d-none', !show);
    }

    function setStart(date, hour) {
        const [hours, minutes] = hour.split(':').map(Number);
        const start = localDate(date);
        start.setHours(hours, minutes);
        App.Utils.UI.setDateTimePickerValue($start(), start);
    }

    function clearStart() {
        $start()[0]?._flatpickr?.clear();
    }

    // The day's free times, with the start kept selected when it is one of them.
    // A start that is not a free time (off the step, a clash) stays in view as
    // Other time, as does whatever was typed once Other time was picked.
    function renderHours(date, hours) {
        const $select = $time().empty();
        const start = currentStart();

        $('<option/>', {value: '', text: hours.length ? lang('pick_a_free_time') : lang('no_free_times_on_day')}).appendTo($select);
        hours.forEach((hour) => $('<option/>', {value: hour, text: timeLabel(date, hour)}).appendTo($select));
        $('<option/>', {value: OTHER, text: lang('other_time')}).appendTo($select);

        if ($select.data('other') === true) {
            $select.val(OTHER);
            showStartField(true);
        } else if (start && start.date === date && hours.includes(start.time)) {
            $select.val(start.time);
            showStartField(false);
        } else if (start && start.date === date) {
            $select.val(OTHER).data('other', true);
            showStartField(true);
        } else {
            $select.val('');
            clearStart();
            showStartField(false);
        }
    }

    function loadHours(date) {
        const request = ++hoursRequest;

        return fetchFree({date}).then((data) => {
            if (request === hoursRequest) {
                renderHours(date, data.hours);
            }
        });
    }

    function selectedDate() {
        const date = picker?.selectedDates[0];
        return date ? isoDate(date) : null;
    }

    // From this month on, the first day with a free slot: the picker lands on it.
    function jumpToFirstFreeDay(year, monthIndex, monthsLeft) {
        return loadDays(year, monthIndex).then((data) => {
            if (!data) {
                return;
            }
            if (data.free.length) {
                picker.setDate(localDate(data.free[0]), false);
                picker.jumpToDate(localDate(data.free[0]));
                return loadHours(data.free[0]);
            }
            if (monthsLeft > 0) {
                const next = new Date(year, monthIndex + 1, 1);
                return jumpToFirstFreeDay(next.getFullYear(), next.getMonth(), monthsLeft - 1);
            }
            picker.jumpToDate(today());
            return loadDays(today().getFullYear(), today().getMonth());
        });
    }

    // The stylist, service or length changed: the marks and the day's times follow.
    function refresh() {
        clearTimeout(refreshTimeout);
        refreshTimeout = setTimeout(() => {
            if (!picker) {
                return;
            }
            loadDays(picker.currentYear, picker.currentMonth);
            const date = selectedDate();
            if (date) {
                loadHours(date);
            }
        }, REFRESH_DELAY);
    }

    function onTimeChange() {
        const value = $time().val();
        $time().data('other', value === OTHER);

        if (value === OTHER) {
            showStartField(true);
            return;
        }

        showStartField(false);
        const date = selectedDate();
        if (value && date) {
            setStart(date, value);
        } else {
            clearStart();
        }
    }

    function onDateChange(dates, dateStr) {
        const date = dates[0];
        if (!date) {
            return;
        }
        loadHours(isoDate(date));
    }

    function initialize() {
        const $date = $('#free-date');

        if (!$date.length) {
            picker = null;
            return;
        }

        days = {free: new Set(), full: new Set()};
        loadedMonth = '';
        $time().data('other', false);

        App.Utils.UI.initializeDatePicker($date, {
            allowInput: false,
            minDate: today(),
            onDayCreate: markDay,
            onMonthChange: (dates, dateStr, instance) => loadDays(instance.currentYear, instance.currentMonth),
            onYearChange: (dates, dateStr, instance) => loadDays(instance.currentYear, instance.currentMonth),
            onChange: onDateChange,
        });
        picker = $date[0]._flatpickr;

        const start = currentStart();
        const now = today();

        if (start && localDate(start.date) < now) {
            // A past start (editing an old appointment) is only reachable as Other time.
            $time().val(OTHER).data('other', true);
            showStartField(true);
            loadDays(now.getFullYear(), now.getMonth());
        } else if (start) {
            picker.setDate(localDate(start.date), false);
            picker.jumpToDate(localDate(start.date));
            loadDays(picker.currentYear, picker.currentMonth);
            loadHours(start.date);
        } else {
            showStartField(false);
            jumpToFirstFreeDay(now.getFullYear(), now.getMonth(), MONTHS_AHEAD);
        }
    }

    App.once('free-slot-picker', () => {
        $(document).on('change', '#free-time', onTimeChange);
        $(document).on('change', '#select-service, #select-provider', refresh);
        $(document).on('input', '#appointment-duration', refresh);
    });

    return {initialize};
})();
