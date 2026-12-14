/* ----------------------------------------------------------------------------
 * Easy!Appointments - Online Appointment Scheduler
 *
 * @package     EasyAppointments
 * @author      A.Tselegidis <alextselegidis@gmail.com>
 * @copyright   Copyright (c) Alex Tselegidis
 * @license     https://opensource.org/licenses/GPL-3.0 - GPLv3
 * @link        https://easyappointments.org
 * @since       v1.5.0
 * ---------------------------------------------------------------------------- */

/**
 * Date utility.
 *
 * This module implements the functionality of dates.
 */
window.App.Utils.Date = (function () {
    /**
     * Format a YYYY-MM-DD HH:mm:ss date string.
     *
     * @param {String|Date} dateValue The date string to be formatted.
     * @param {String} [dateFormatType] The date format type value ("DMY", "MDY" or "YMD").
     * @param {String} [timeFormatType] The time format type value ("regular", "military").
     * @param {Boolean} [withHours] Whether to add hours to the returned string.

     * @return {String} Returns the formatted string.
     */
    function format(dateValue, dateFormatType = 'YMD', timeFormatType = 'regular', withHours = false) {
        const dateMoment = moment(dateValue);

        if (!dateMoment.isValid()) {
            throw new Error(`Invalid date value provided: ${dateValue}`);
        }

        let dateFormat;

        switch (dateFormatType) {
            case 'DMY':
                dateFormat = 'DD/MM/YYYY';
                break;

            case 'MDY':
                dateFormat = 'MM/DD/YYYY';
                break;

            case 'YMD':
                dateFormat = 'YYYY/MM/DD';
                break;

            default:
                throw new Error(`Invalid date format type provided: ${dateFormatType}`);
        }

        let timeFormat;

        switch (timeFormatType) {
            case 'regular':
                timeFormat = 'h:mm a';
                break;
            case 'military':
                timeFormat = 'HH:mm';
                break;
            default:
                throw new Error(`Invalid time format type provided: ${timeFormatType}`);
        }

        const format = withHours ? `${dateFormat} ${timeFormat}` : dateFormat;

        return dateMoment.format(format);
    }

    // Moment patterns for the Date display styles, by Date Format order; the
    // same texts DateDisplay writes on the server. Numeric is format() above.
    const DISPLAY_PATTERNS = {
        DMY: {
            month_short: 'D MMM YYYY',
            month_long: 'D MMMM YYYY',
            day_short: 'ddd D MMM YYYY',
            day_long: 'dddd D MMMM YYYY',
        },
        MDY: {
            month_short: 'MMM D, YYYY',
            month_long: 'MMMM D, YYYY',
            day_short: 'ddd, MMM D, YYYY',
            day_long: 'dddd, MMMM D, YYYY',
        },
        YMD: {
            month_short: 'YYYY MMM D',
            month_long: 'YYYY MMMM D',
            day_short: 'YYYY MMM D, ddd',
            day_long: 'YYYY MMMM D, dddd',
        },
    };

    const NUMERIC_PATTERNS = {DMY: 'DD/MM/YYYY', MDY: 'MM/DD/YYYY', YMD: 'YYYY/MM/DD'};

    /**
     * The moment pattern for a date in the Date Format order and Date display style of the settings.
     *
     * @param {Boolean} [weekday] False leaves the day name out of the styles that have one.
     *
     * @return {String}
     */
    function displayPattern(weekday = true) {
        const order = NUMERIC_PATTERNS[vars('date_format')] ? vars('date_format') : 'DMY';
        let style = vars('date_display') || 'numeric';

        if (!weekday) {
            style = {day_short: 'month_short', day_long: 'month_long'}[style] || style;
        }

        return DISPLAY_PATTERNS[order][style] || NUMERIC_PATTERNS[order];
    }

    /**
     * Write a date for reading, as the Date display setting says. Date fields keep format().
     *
     * @param {String|Date} dateValue The date to write.
     * @param {Boolean} [withHours] Whether to add the time.
     *
     * @return {String}
     */
    function display(dateValue, withHours = false) {
        const dateMoment = moment(dateValue);

        if (!dateMoment.isValid()) {
            throw new Error(`Invalid date value provided: ${dateValue}`);
        }

        const timeFormat = vars('time_format') === 'military' ? 'HH:mm' : 'h:mm a';

        return dateMoment.format(withHours ? `${displayPattern()} ${timeFormat}` : displayPattern());
    }

    /**
     * Get the Id of a Weekday using the US week format and day names (Sunday=0) as used in the JS code of the
     * application, case-insensitive, short and long names supported.
     *
     * @param {String} weekDayName The weekday name among Sunday, Monday, Tuesday, Wednesday, Thursday, Friday,
     * Saturday.

     * @return {Number} Returns the ID of the weekday.
     */
    function getWeekdayId(weekDayName) {
        let result;

        switch (weekDayName.toLowerCase()) {
            case 'sunday':
            case 'sun':
                result = 0;
                break;

            case 'monday':
            case 'mon':
                result = 1;
                break;

            case 'tuesday':
            case 'tue':
                result = 2;
                break;

            case 'wednesday':
            case 'wed':
                result = 3;
                break;

            case 'thursday':
            case 'thu':
                result = 4;
                break;

            case 'friday':
            case 'fri':
                result = 5;
                break;

            case 'saturday':
            case 'sat':
                result = 6;
                break;

            default:
                throw new Error(`Invalid weekday name provided: ${weekDayName}`);
        }

        return result;
    }

    /**
     * Sort a dictionary where keys are weekdays
     *
     * @param {Object} weekDictionary A dictionary with weekdays as keys.
     * @param {Number} startDayId Id of the first day to start sorting (From 0 for sunday to 6 for saturday).

     * @return {Object} Returns a sorted dictionary
     */
    function sortWeekDictionary(weekDictionary, startDayId) {
        const sortedWeekDictionary = {};

        for (let i = startDayId; i < startDayId + 7; i++) {
            const weekdayName = getWeekdayName(i % 7);
            sortedWeekDictionary[weekdayName] = weekDictionary[weekdayName];
        }

        return sortedWeekDictionary;
    }

    /**
     * Get the name in lowercase of a Weekday using its Id.
     *
     * @param {Number} weekDayId The Id (From 0 for sunday to 6 for saturday).

     * @return {String} Returns the name of the weekday.
     */
    function getWeekdayName(weekDayId) {
        let result;

        switch (weekDayId) {
            case 0:
                result = 'sunday';
                break;

            case 1:
                result = 'monday';
                break;

            case 2:
                result = 'tuesday';
                break;

            case 3:
                result = 'wednesday';
                break;

            case 4:
                result = 'thursday';
                break;

            case 5:
                result = 'friday';
                break;

            case 6:
                result = 'saturday';
                break;

            default:
                throw new Error(`Invalid weekday Id provided: ${weekDayId}`);
        }

        return result;
    }

    return {
        format,
        display,
        displayPattern,
        getWeekdayId,
        sortWeekDictionary,
        getWeekdayName,
    };
})();
