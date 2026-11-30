require "application_system_test_case"

# The server rendered appointments page: provider day columns, filters and
# navigation as URL state, entries opening the event dialog.
class AppointmentsPageTest < ApplicationSystemTestCase
  setup do
    # From tomorrow: the popover shows Cancel only while the appointment is ahead.
    @date = working_day(0)
    Appointment.create!(id_users_provider: users(:zane).id, id_users_customer: users(:jx).id, id_services: services(:haircut).id,
                        start_datetime: @date.to_time.change(hour: 11), end_datetime: @date.to_time.change(hour: 11, min: 30),
                        appointment_status: AppointmentStatus.of("booked"), notes: "Morning cut")
    login_as_admin
  end

  test "Messages in the popover leaves the day frame for the customer's messages page" do
    visit appointments_url(date: @date)
    find(".day-entry-appointment", text: "JX - Trim Cut", wait: 5).click
    within(".popover", wait: 5) { click_on "Messages" }
    assert_current_path(messages_customer_path(users(:jx)), wait: 5)
    assert_selector "#message-body", wait: 5
    assert_no_text "Content missing"
  end

  test "columns list the day's entries, a free slot opens a prefilled dialog, and the toolbar is URL state" do
    visit appointments_url(date: @date)
    assert_selector ".provider-column[data-provider-id='#{users(:zane).id}'] h6", text: "Zane", wait: 5
    within(".provider-column[data-provider-id='#{users(:zane).id}']") do
      assert_selector ".day-entry-appointment", text: "JX - Trim Cut"
      assert_selector ".day-entry-appointment", text: "11:00 am - 11:30 am"
      assert_selector ".day-entry-free", minimum: 1
      first(".day-entry-free").click
    end
    assert_selector "#save-appointment", visible: true, wait: 5
    assert_equal users(:zane).id.to_s, find("#select-provider").value
    assert_match(/9:00 am/, find("#start-datetime").value)
    wait_for_modal
    within(find("#save-appointment").ancestor(".modal")) { click_on "Cancel" }
    assert_no_selector ".modal.show", wait: 5

    find(".day-entry-appointment", text: "JX - Trim Cut").click
    assert_selector ".popover", wait: 5
    popover_top, header_bottom = page.evaluate_script(
      "[document.querySelector('.popover').getBoundingClientRect().top, document.getElementById('header').getBoundingClientRect().bottom]"
    )
    assert_operator popover_top, :>=, header_bottom, "the popover is hidden under the header"
    within(".popover", wait: 5) do
      assert_text "JX"
      assert_text "Morning cut"
      assert_selector "a", text: "Messages"
      assert_selector ".cancel-popover", visible: true
      click_on "Edit"
    end
    assert_no_selector ".popover", wait: 5
    assert_selector "#save-appointment", visible: true, wait: 5
    assert_field "appointment-notes", with: "Morning cut"
    wait_for_modal
    within(find("#save-appointment").ancestor(".modal")) { click_on "Cancel" }
    assert_no_selector ".modal.show", wait: 5

    find("#next-day").click
    assert_current_path(/date=#{@date + 1}/, wait: 5)
    find("#previous-day").click
    assert_current_path(/date=#{@date}/, wait: 5)
    select "3 Days", from: "select-day-interval"
    assert_current_path(/days=3/, wait: 5)
    assert_selector ".date-column", count: 3, wait: 5

    find("#status-filter button").click
    uncheck "Booked"
    assert_no_selector ".day-entry-appointment", text: "JX - Trim Cut", wait: 5
    assert_current_path(/statuses/, wait: 5)
  end

  LAYOUT = <<~JS.freeze
    (() => {
      const box = (el) => el.getBoundingClientRect();
      const view = document.querySelector('#calendar .calendar-view');
      return {
        viewWidth: view.clientWidth, scrolls: view.scrollWidth > view.clientWidth,
        title: box(document.querySelector('.date-column-title')),
        columns: [...document.querySelectorAll('.provider-column')].map((el) => {
          const r = box(el); return { top: r.top, bottom: r.bottom, width: r.width };
        })
      };
    })()
  JS

  test "each date lists its stylists one under another at full width" do
    5.times do |index|
      provider = User.create!(name: "Stylist #{index}", email: "stylist#{index}@example.org", role: users(:zane).role,
                              timezone: "Europe/London")
      provider.create_settings!(username: "stylist#{index}", password: Passwords.hash("stylistpass1"),
                                working_plan: user_settings(:zane).working_plan)
      ServiceProviderLink.create!(id_users: provider.id, id_services: services(:haircut).id)
    end
    [ 1400, 800, 420 ].each do |width|
      resize_window(width, 900)
      visit appointments_url(date: @date)
      assert_selector ".provider-column", count: 6, wait: 5
      overlaps = page.evaluate_script(<<~JS)
        (() => {
          const boxes = ['#today', '#select-date', '#toggle-series'].map((s) => document.querySelector(s).getBoundingClientRect());
          const hit = (a, b) => a.left < b.right - 1 && b.left < a.right - 1 && a.top < b.bottom - 1 && b.top < a.bottom - 1;
          return hit(boxes[0], boxes[1]) || hit(boxes[1], boxes[2]) || hit(boxes[0], boxes[2]);
        })()
      JS
      assert_not overlaps, "#{width}px: Today, the date and Repeating Appointments overlap"
      layout = page.evaluate_script(LAYOUT)
      assert_not layout["scrolls"], "#{width}px: the list scrolls sideways"
      assert_operator layout["title"]["bottom"], :<=, layout["columns"].first["top"] + 1, "#{width}px: date heading above the stylists"
      layout["columns"].each_cons(2) do |above, below|
        assert_operator below["top"], :>=, above["bottom"] - 1, "#{width}px: stylists must stack"
      end
      layout["columns"].each do |column|
        assert_operator column["width"], :>=, layout["viewWidth"] * 0.95, "#{width}px: stylist not full width"
      end
    end
  end

  def column_ids
    all(".provider-column").map { |column| column["data-provider-id"].to_i }
  end

  test "the stylist dropdown: Working by default, a ticked stylist replaces it, All and Clear, menu stays open" do
    riley = User.create!(name: "Riley", email: "riley@example.org", role: users(:zane).role, timezone: "Europe/London")
    riley.create_settings!(username: "riley", password: Passwords.hash("rileypass1"), working_plan: user_settings(:zane).working_plan)
    ServiceProviderLink.create!(id_users: riley.id, id_services: services(:haircut).id)
    zane = users(:zane)
    visit appointments_url(date: @date)
    assert_selector ".provider-column", count: 2, wait: 5

    find("#provider-filter .dropdown-toggle").click
    within("#provider-filter") do
      assert_selector "input[data-tick=working]:checked"
      find("input[value='#{zane.id}']").check
    end
    assert_current_path(/providers/, wait: 5)
    assert_selector ".provider-column", count: 1, wait: 5
    assert_equal [ zane.id ], column_ids
    assert_selector "#provider-filter .dropdown-menu.show", wait: 5
    assert_selector "#provider-filter .dropdown-toggle", text: "Providers (1)"
    assert_selector "#provider-filter input[data-tick=working]:not(:checked)"

    within("#provider-filter") { click_on "All Providers" }
    assert_selector ".provider-column", count: 2, wait: 5
    assert_selector "#provider-filter input[value='#{riley.id}']:checked", wait: 5
    assert_selector "#provider-filter .dropdown-toggle", text: /\AProviders\z/
    # Everything ticked travels short: one "all" for stylists, nothing for services.
    assert_current_path(/providers%5B%5D=all/, wait: 5)
    assert_no_match(/providers%5B%5D=#{zane.id}|services/, page.current_url)

    within("#provider-filter") { click_on "Clear Providers" }
    assert_no_selector ".provider-column", wait: 5
    assert_selector "#provider-filter .dropdown-toggle", text: "Providers (0)", wait: 5

    find("#provider-filter input[data-tick=working]").check
    assert_selector ".provider-column", count: 2, wait: 5
    assert_selector "#provider-filter input[data-tick=working]:checked", wait: 5
    assert_no_selector "#provider-filter input[type=checkbox]:not([data-tick]):checked"
  end

  test "the service dropdown: Clear hides every appointment and one ticked service shows only its own" do
    visit appointments_url(date: @date)
    assert_selector ".day-entry-appointment", text: "JX - Trim Cut", wait: 5
    find("#service-filter .dropdown-toggle").click
    style = page.evaluate_script(<<~JS)
      (() => {
        const css = (selector) => getComputedStyle(document.querySelector(selector));
        return { toggles: ['#provider-filter', '#service-filter', '#status-filter'].map((id) => css(id + ' .dropdown-toggle').fontWeight),
                 menu: css('#service-filter .dropdown-menu').maxHeight };
      })()
    JS
    assert_equal %w[400 400 400], style["toggles"], "the filter buttons are not bold"
    assert_not_equal "none", style["menu"], "a long list scrolls inside the menu"
    within("#service-filter") { click_on "Clear Services" }
    assert_no_selector ".day-entry-appointment", wait: 5
    assert_selector "#service-filter .dropdown-toggle", text: "Services (0)", wait: 5

    find("#service-filter input[value='#{services(:haircut).id}']").check
    assert_selector ".day-entry-appointment", text: "JX - Trim Cut", wait: 5
    assert_selector "#service-filter .dropdown-toggle", text: "Services (1)"
  end

  def start_book_again
    visit appointments_url(date: @date)
    find(".day-entry-appointment", text: "JX - Trim Cut", wait: 5).click
    within(".popover", wait: 5) { click_on "Book again" }
    assert_selector "#book-again-notice", text: "Book again for JX", wait: 5
    assert_no_selector ".modal.show"
  end

  test "Book again on the List: the free slot clicked opens the booking copied from the appointment" do
    start_book_again
    first(".provider-column .day-entry-free").click
    assert_selector "#save-appointment", visible: true, wait: 5
    wait_for_modal
    within(find("#save-appointment").ancestor(".modal")) do
      assert_field "name", with: "JX"
      assert_select "select-service", selected: "Trim Cut"
      assert_select "select-provider", selected: "Zane"
      assert_match(/9:00 am/, find("#start-datetime").value)
      assert_field "appointment-duration", with: "30"
      assert_field "appointment-notes", with: "Morning cut"
    end
    assert_no_selector "#book-again-notice"
  end

  test "closing the Book again notice, or Escape, ends the slot pick and a free slot opens a plain booking" do
    start_book_again
    find("#book-again-notice .btn-close").click
    assert_no_selector "#book-again-notice"
    first(".provider-column .day-entry-free").click
    assert_selector "#save-appointment", visible: true, wait: 5
    wait_for_modal
    within(find("#save-appointment").ancestor(".modal")) do
      assert_field "name", with: ""
      click_on "Cancel"
    end
    assert_no_selector ".modal.show", wait: 5

    start_book_again
    page.send_keys(:escape)
    assert_no_selector "#book-again-notice"
  end
end

class AppointmentsPageRefreshTest < ApplicationSystemTestCase
  test "a saved appointment appears in the day column without any filter interaction" do
    date = working_day(0, from: Date.current)
    login_as_admin
    visit appointments_url(date: date)
    assert_selector ".provider-column[data-provider-id='#{users(:zane).id}']", wait: 5
    assert_no_selector ".day-entry-appointment", text: "JX - "

    first(".provider-column .day-entry-free").click
    assert_selector "#save-appointment", visible: true, wait: 5
    wait_for_modal
    within(find("#save-appointment").ancestor(".modal")) do
      click_on "Select"
      assert_selector "#existing-customers-list div", text: "JX", wait: 5
      find("#existing-customers-list div", text: "JX").click
      click_on "Save"
    end
    confirm_modal "New Appointment", "No"
    assert_text "Appointment saved", wait: 10
    assert_selector ".day-entry-appointment", text: "JX - ", wait: 10
    assert_current_path(/date=#{date}/)
  end

  test "the appointments page shows no calendar after the calendar page was visited" do
    login_as_admin
    visit calendar_url
    assert_selector "#calendar .fc-view-harness", wait: 10
    within("#header") { click_on "List", match: :first }
    assert_selector "#day-filter", wait: 5
    sleep 0.5
    assert_no_selector "#calendar .fc-view-harness"
  end

  test "the repeating appointments list stays alone after the day view reloads" do
    login_as_admin
    visit appointments_url
    assert_selector "#day-filter", wait: 5
    find("#toggle-series").click
    assert_selector "#series-view", visible: true, wait: 5
    page.execute_script("document.querySelector('#calendar .calendar-view').dataset.stale = '1'")
    find("#reload-appointments").click
    assert_no_selector ".calendar-view[data-stale]", visible: :all, wait: 5
    assert_selector "#calendar .calendar-view.d-none", visible: :all
    assert_selector "#series-view:not(.d-none)"
    find("#toggle-series").click
    assert_selector "#calendar .calendar-view:not(.d-none)", wait: 5
  end

  test "a stylist whose browser remembers the series view still sees the day view" do
    visit logout_url
    visit login_url
    assert_selector "#login", wait: 15
    fill_in "username", with: "janedoe"
    fill_in "password", with: "janedoe1"
    find("#login").click
    assert_current_path %r{/appointments}, wait: 10
    page.execute_script("window.localStorage.setItem('OpenAppointments.SeriesView', '1')")
    visit appointments_url(date: working_day(0))
    assert_selector ".provider-column", wait: 5
    assert_no_selector "#toggle-series"
    assert_no_selector ".calendar-view.d-none", visible: :all
  ensure
    page.execute_script("window.localStorage.removeItem('OpenAppointments.SeriesView')")
  end

  # The button sits inside the filter form: a submit button there would load
  # the frame a second time through the form and replace entries a click may
  # already hold.
  test "the Refresh button loads the day view once" do
    login_as_admin
    visit appointments_url
    assert_selector "#day-filter", wait: 5
    page.execute_script(<<~JS)
      window.dayViewLoads = 0;
      document.addEventListener('turbo:frame-load', (event) => {
        if (event.target.id === 'day_view') window.dayViewLoads += 1;
      });
    JS
    find("#reload-appointments").click
    assert_selector "#day-filter", wait: 5
    sleep 1
    assert_equal 1, page.evaluate_script("window.dayViewLoads")
  end

  test "the reload button still works on the calendar page after the appointments page was visited" do
    login_as_admin
    visit appointments_url
    assert_selector "#day-filter", wait: 5
    within("#header") { click_on "Calendar", match: :first }
    assert_selector "#calendar .fc-view-harness", wait: 10
    page.driver.browser.logs.get(:browser)
    find("#reload-appointments").click
    sleep 0.5
    errors = page.driver.browser.logs.get(:browser).select { |log| log.level == "SEVERE" }.map(&:message).reject { |m| m.include?("404") }
    assert_empty errors
  end
end
