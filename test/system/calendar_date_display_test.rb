require "application_system_test_case"

# The Calendar writes dates the way Settings > General says: the Date Format
# order and the Date display style, in the title, the Week view column heads
# and the appointment popover.
class CalendarDateDisplayTest < ApplicationSystemTestCase
  MONDAY = Date.new(2026, 7, 20)

  def open_calendar(view, date_format:, date_display:)
    Setting.set("date_format", date_format)
    Setting.set("date_display", date_display)
    login_as_admin
    page.execute_script("window.localStorage.clear()")
    visit calendar_url
    find(".fc-#{view}-button", wait: 10).click
    page.execute_script("$('#calendar').data('fullCalendar').gotoDate(arguments[0])", MONDAY.to_s)
  end

  def title = find("#calendar .fc-toolbar-title", wait: 10).text

  test "the Day view title names the day of the week when the date display does" do
    open_calendar("resourceTimeGridDay", date_format: "DMY", date_display: "day_long")
    assert_selector "#calendar .fc-toolbar-title", text: "Monday 20 July 2026", exact_text: true, wait: 10
  end

  test "the Day view title follows the date format order and a short style" do
    open_calendar("resourceTimeGridDay", date_format: "MDY", date_display: "day_short")
    assert_selector "#calendar .fc-toolbar-title", text: "Mon, Jul 20, 2026", exact_text: true, wait: 10
  end

  test "a numeric date display gives a numeric Day view title" do
    open_calendar("resourceTimeGridDay", date_format: "DMY", date_display: "numeric")
    assert_selector "#calendar .fc-toolbar-title", text: "20/07/2026", exact_text: true, wait: 10
  end

  test "the Week view title is the range without day names and its columns name the month" do
    open_calendar("timeGridWeek", date_format: "DMY", date_display: "day_long")
    assert_selector "#calendar .fc-toolbar-title", text: "19 July 2026 – 25 July 2026", exact_text: true, wait: 10
    assert_selector "#calendar .fc-col-header-cell", text: "Mon 20 Jul", wait: 10
  end

  test "the Week view columns stay numeric with a numeric date display" do
    open_calendar("timeGridWeek", date_format: "DMY", date_display: "numeric")
    assert_selector "#calendar .fc-col-header-cell", text: "Mon 20/7", wait: 10
  end

  test "the Month view title names the month" do
    open_calendar("dayGridMonth", date_format: "DMY", date_display: "day_short")
    assert_selector "#calendar .fc-toolbar-title", text: "Jul 2026", exact_text: true, wait: 10
  end

  test "the appointment popover writes its start and end in the date display" do
    Setting.set("time_format", "military")
    Appointment.create!(provider: users(:zane), customer: users(:jx), service: services(:haircut),
                        start_datetime: MONDAY.to_time + 16.hours, end_datetime: MONDAY.to_time + 16.5.hours,
                        appointment_status: AppointmentStatus.of("booked"))
    open_calendar("timeGridWeek", date_format: "DMY", date_display: "day_long")
    find("#calendar .fc-timegrid-event", text: "16:00", wait: 10).click
    assert_selector ".popover", text: "Monday 20 July 2026 16:00", wait: 5
  end
end
