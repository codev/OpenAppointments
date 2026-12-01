require "application_system_test_case"

# The event dialogs' free slot picker: the first day with a gap, marked days,
# the free times of a day, Other time, the edited appointment's own slot, and
# the busy time dialog's times free for every ticked stylist, with its overlap
# tick box in place of Other time.
class FreeSlotPickerTest < ApplicationSystemTestCase
  setup do
    login_as_admin
  end

  def open_new_appointment
    visit appointments_url
    assert_selector "#insert-appointment", visible: :all, wait: 10
    find("#calendar-actions [data-bs-toggle=dropdown]").click
    find("#insert-appointment").click
    assert_selector "#save-appointment", visible: true, wait: 5
    wait_for_modal
  end

  def modal = find("#save-appointment").ancestor(".modal")

  # The first day from today with a gap of the length in Zane's diary, as the server sees it.
  def first_free_day(duration = 30)
    engine = Availability::Engine.new
    (Date.current..Date.current + 60).find { |date| engine.free_hours(date.to_s, users(:zane), duration).any? }
  end

  def open_new_busy_time
    visit appointments_url
    assert_selector "#insert-unavailability", visible: :all, wait: 10
    find("#calendar-actions [data-bs-toggle=dropdown]").click
    find("#insert-unavailability").click
    assert_selector "#save-unavailability", visible: true, wait: 5
    wait_for_modal
  end

  def label(hour) = Time.parse(hour).strftime("%-l:%M %P")

  def day_cell(date) = "#free-slot-picker .flatpickr-day[aria-label='#{date.strftime('%B %-d, %Y')}']"

  test "a new appointment lands on the first day with a free slot and a picked time sets the start" do
    first = first_free_day
    hours = Availability::Engine.new.free_hours(first.to_s, users(:zane), 30)
    open_new_appointment
    within(modal) do
      select "Trim Cut", from: "select-service"
      select "Zane", from: "select-provider"
      assert_field "free-date", with: first.strftime("%d/%m/%Y"), wait: 5
      assert_selector "#free-time option", count: hours.length + 2, wait: 5
      assert_select "free-time", selected: "Pick a free time", options: [ "Pick a free time" ] + hours.map { |hour| label(hour) } + [ "Other time" ]
      assert_no_selector "#start-datetime-field"

      select label(hours[1]), from: "free-time"
      assert_equal "#{first.strftime('%d/%m/%Y')} #{label(hours[1])}", find("#start-datetime", visible: :all).value
      assert_no_selector "#start-datetime-field"

      click_on "Select"
      find("#existing-customers-list div", text: "JX", wait: 5).click
      fill_in "appointment-notes", with: "Picked slot"
      click_on "Save"
    end
    confirm_modal "New Appointment", "No"
    assert_text "Appointment saved", wait: 10
    appointment = Appointment.find_by!(notes: "Picked slot")
    assert_equal "#{first} #{hours[1]}", appointment.start_datetime.strftime("%Y-%m-%d %H:%M")
    assert_equal 30, appointment.duration_minutes
  end

  test "days are marked: a dot on days with a gap, a mid grey on busy days, a light grey on closed days" do
    first = first_free_day
    busy = working_day(1, from: first + 1)
    Appointment.create!(provider: users(:zane), service: services(:haircut), customer: users(:jx), is_unavailability: true,
                        start_datetime: busy.to_time.change(hour: 9), end_datetime: busy.to_time.change(hour: 18))
    closed = (first..first + 6).find { |date| !users(:zane).working_plan[date.strftime("%A").downcase] && date.month == first.month }

    open_new_appointment
    within(modal) do
      select "Trim Cut", from: "select-service"
      select "Zane", from: "select-provider"
      assert_field "free-date", with: first.strftime("%d/%m/%Y"), wait: 5
      find("#free-date").click
      assert_selector "#{day_cell(first)}.free-day", wait: 5
      if busy.month == first.month
        assert_selector "#{day_cell(busy)}.full-day"
        find(day_cell(busy)).click
        assert_select "free-time", selected: "No free times on this day", wait: 5
        assert_select "free-time", options: [ "No free times on this day", "Other time" ]
        find("#free-date").click # choosing a day closes the calendar
      end
      assert_selector "#{day_cell(closed)}.closed-day", wait: 5 if closed
    end
  end

  test "a longer length empties the day's times and Other time shows the start field" do
    first = first_free_day
    open_new_appointment
    within(modal) do
      select "Trim Cut", from: "select-service"
      select "Zane", from: "select-provider"
      assert_field "free-date", with: first.strftime("%d/%m/%Y"), wait: 5
      assert_selector "#free-time option", minimum: 3, wait: 5
      fill_in "appointment-duration", with: "600"
      assert_select "free-time", selected: "No free times on this day", wait: 5
      assert_no_selector "#start-datetime-field"
      select "Other time", from: "free-time"
      assert_selector "#start-datetime-field", visible: true
      assert_field "start-datetime", with: ""
    end
  end

  test "editing keeps the appointment's own slot selected and a length it no longer fits falls back to Other time" do
    date = working_day(0)
    Appointment.create!(id_users_provider: users(:zane).id, id_users_customer: users(:jx).id, id_services: services(:haircut).id,
                        start_datetime: date.to_time.change(hour: 11), end_datetime: date.to_time.change(hour: 11, min: 30),
                        appointment_status: AppointmentStatus.of("booked"), notes: "Own slot")
    visit appointments_url(date: date)
    find(".day-entry-appointment", text: "JX - Trim Cut", wait: 5).click
    within(".popover", wait: 5) { click_on "Edit" }
    assert_selector "#save-appointment", visible: true, wait: 5
    wait_for_modal
    within(modal) do
      assert_field "free-date", with: date.strftime("%d/%m/%Y"), wait: 5
      assert_select "free-time", selected: "11:00 am", wait: 5
      assert_no_selector "#start-datetime-field"

      fill_in "appointment-duration", with: "600"
      assert_select "free-time", selected: "Other time", wait: 5
      assert_field "start-datetime", with: "#{date.strftime('%d/%m/%Y')} 11:00 am"
    end
  end

  # Busy time: no service, so a 15 minute step; a time counts when every ticked
  # stylist is free at it.
  test "a busy time for two stylists lists the times free for both and saves a row each" do
    other = User.create!(name: "Other", email: "other@example.org", role: users(:zane).role, timezone: "Europe/London")
    other.create_settings!(username: "other", password: Passwords.hash("stylistpass1"), working_plan: users(:zane).settings.working_plan)
    ServiceProviderLink.create!(id_users: other.id, id_services: services(:haircut).id)
    first = (Date.current..Date.current + 60).find { |date| FreeSlotLookup.new([ users(:zane) ], 60).hours(date.to_s).any? }
    zane_hours = FreeSlotLookup.new([ users(:zane) ], 60).hours(first.to_s)
    Appointment.create!(provider: other, is_unavailability: true, notes: "Other's day",
                        start_datetime: first.to_time.change(hour: 9), end_datetime: first.to_time.change(hour: 17))

    open_new_busy_time
    within(find("#save-unavailability").ancestor(".modal")) do
      assert_field "unavailability-duration", with: "30", disabled: true
      assert_no_selector "#unavailability-end"
      assert_selector "#save-unavailability[disabled]"
      assert_selector "#unavailability-duration[disabled]"
      assert_selector "#unavailability-form.stylist-gated"
      check "Zane"
      assert_no_selector "#save-unavailability[disabled]"
      assert_no_selector "#unavailability-form.stylist-gated"
      fill_in "unavailability-duration", with: "60"
      assert_field "free-date", with: first.strftime("%d/%m/%Y"), wait: 5
      assert_select "free-time", options: [ "Pick a free time" ] + zane_hours.map { |hour| label(hour) }, wait: 5

      check "Other"
      assert_select "free-time", options: [ "Pick a free time", "5:00 pm" ], wait: 5
      select "5:00 pm", from: "free-time"
      assert_no_selector "#start-datetime-field"

      # The overlap box swaps the list for the start field and keeps the time; unticking offers the list afresh.
      check "Allow overlapping with existing appointments"
      assert_no_selector "#free-time-field"
      assert_field "start-datetime", with: "#{first.strftime('%d/%m/%Y')} 5:00 pm"
      uncheck "Allow overlapping with existing appointments"
      assert_selector "#free-time-field", visible: true
      assert_no_selector "#start-datetime-field"
      assert_select "free-time", selected: "Pick a free time", wait: 5
      select "5:00 pm", from: "free-time"
      fill_in "unavailability-notes", with: "Both free"
      click_on "Save"
    end
    assert_text "Busy time saved", wait: 10
    rows = Appointment.unavailabilities.where(notes: "Both free")
    assert_equal [ other.id, users(:zane).id ].sort, rows.map(&:id_users_provider).sort
    assert rows.all? { |row| row.start_datetime.strftime("%Y-%m-%d %H:%M") == "#{first} 17:00" && row.duration_minutes == 60 }
  end

  test "editing a busy time whose start is not a free time opens with overlap allowed and its start shown" do
    date = working_day(0)
    Appointment.create!(provider: users(:zane), is_unavailability: true, notes: "Off grid", unavailability_type: unavailability_types(:meeting),
                        start_datetime: date.to_time.change(hour: 11, min: 5), end_datetime: date.to_time.change(hour: 12, min: 5))
    visit appointments_url(date: date)
    find(".day-entry-unavailability", text: "Off grid", wait: 5).click
    within(".popover", wait: 5) { click_on "Edit" }
    assert_selector "#save-unavailability", visible: true, wait: 5
    wait_for_modal
    within(find("#save-unavailability").ancestor(".modal")) do
      assert_checked_field "Allow overlapping with existing appointments", wait: 5
      assert_no_selector "#free-time-field"
      assert_field "start-datetime", with: "#{date.strftime('%d/%m/%Y')} 11:05 am"
      assert_field "unavailability-duration", with: "60"
    end
  end
end
