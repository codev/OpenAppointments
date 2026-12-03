require "test_helper"

class CalendarTest < ActionDispatch::IntegrationTest
  def login_admin
    post "/login/validate", params: { username: "administrator", password: "administrator1" }
    assert_equal true, response.parsed_body["success"]
  end

  def login_provider
    post "/login/validate", params: { username: "janedoe", password: "janedoe1" }
    assert_equal true, response.parsed_body["success"]
  end

  test "calendar page requires session then renders" do
    get "/calendar"
    assert_redirected_to "/login"

    login_admin
    get "/calendar"
    assert_response :success
    assert_match "window.vars", response.body
  end

  test "a stylist has no stylist dropdown on the calendar and is the stylist in focus" do
    login_provider
    get "/calendar"
    assert_select "#provider-filter", count: 0
    assert_select "#service-filter"
    assert_select "#select-filter-item option[selected][value=?]", users(:zane).id.to_s
  end

  test "calendar is the calendar view and appointments is the table view" do
    login_admin
    get "/calendar"
    assert_match 'id="select-filter-item"', response.body
    assert_match "pages/calendar", response.body
    assert_select "#provider-filter input[data-tick=working]", count: 0
    assert_select "#provider-filter input[value=?][checked]", users(:zane).id.to_s
    assert_select "#provider-filter input[name]", count: 0
    assert_select "#service-filter input[value=?][checked]", services(:haircut).id.to_s
    # The hidden select only holds the one stylist in focus for sync, the feed and new events.
    assert_select "#select-filter-item option[type=service]", count: 0
    assert_select "#select-filter-item option[value=all]"
    get "/appointments"
    assert_response :success
    assert_match 'id="select-day-interval"', response.body
    assert_match 'id="provider-filter"', response.body
    assert_match "pages/appointments", response.body
  end

  # The Day view's stylist columns come from FullCalendar Premium, used under
  # its GPLv3 option (the app is AGPLv3). Same version as the Standard bundle
  # it replaced, so the Week and Month views are unchanged.
  test "the calendar ships the FullCalendar Premium bundle under its GPL key" do
    bundle = Rails.root.join("vendor/assets/vendor/fullcalendar/index.global.min.js").read
    assert bundle.include?("FullCalendar Premium Bundle v6.1.19"), "not the Premium 6.1.19 bundle"
    assert bundle.include?("resourceTimeGridDay"), "bundle has no resource day view"
    options = Rails.root.join("app/javascript/utils/calendar_events.js").read
    assert_match "schedulerLicenseKey: 'GPL-My-Project-Is-Open-Source'", options
  end

  test "calendar vars carry the custom field labels for the event popover" do
    Setting.set("label_custom_field_1", "Pronouns")
    login_admin
    get "/calendar"
    assert_match '"label_custom_field_1":"Pronouns"', response.body
  end

  test "get_calendar_appointments with provider filter returns EA shape" do
    login_admin
    post "/calendar/get_calendar_appointments", params: {
      record_id: users(:zane).id, filter_type: "provider",
      start_date: "2026-07-19", end_date: "2026-07-21"
    }
    assert_response :success
    body = response.parsed_body
    assert_equal 1, body["appointments"].length
    appointment = body["appointments"].first
    assert_equal "2026-07-20 10:00:00", appointment["start_datetime"]
    assert_equal "abc123def456", appointment["hash"]
    assert_equal "Zane", appointment["provider"]["name"]
    assert_equal "Trim Cut", appointment["service"]["name"]
    assert_equal "JX", appointment["customer"]["name"]
    assert_equal 0, appointment["customer"]["unread_messages"]
    assert appointment["provider"]["settings"].key?("working_plan")
    assert_not appointment["provider"]["settings"].key?("password")
    assert_equal 1, body["unavailabilities"].length
    assert_equal true, body["unavailabilities"].first["is_unavailability"]
    assert body.key?("blocked_periods")
  end

  test "calendar appointments carry the customer unread message count" do
    2.times do |i|
      Message.create!(direction: "incoming", channel: "smsgateway", status: "received",
                      customer: users(:jx), body: "reply #{i}", from_address: "+447700900123")
    end

    login_admin
    post "/calendar/get_calendar_appointments", params: {
      record_id: users(:zane).id, filter_type: "provider",
      start_date: "2026-07-19", end_date: "2026-07-21"
    }
    assert_response :success
    assert_equal 2, response.parsed_body["appointments"].first["customer"]["unread_messages"]
  end

  test "get_calendar_appointments service filter excludes unavailabilities" do
    login_admin
    post "/calendar/get_calendar_appointments", params: {
      record_id: services(:haircut).id, filter_type: "service",
      start_date: "2026-07-19", end_date: "2026-07-21"
    }
    body = response.parsed_body
    assert_equal 1, body["appointments"].length
    assert_empty body["unavailabilities"]
  end

  test "get_calendar_appointments without filter type returns empty sets" do
    login_admin
    post "/calendar/get_calendar_appointments", params: {
      record_id: "5", start_date: "2026-07-19", end_date: "2026-07-21"
    }
    assert_equal({ "appointments" => [], "unavailabilities" => [] }, response.parsed_body)
  end

  test "save_appointment creates appointment with new customer" do
    login_admin
    assert_difference [ "Appointment.appointments.count", "User.customers.count" ], 1 do
      post "/calendar/save_appointment", params: {
        customer_data: { name: "Cal Endar", email: "cal@example.org",
                         phone_number: "+447700900999" },
        appointment_data: { start_datetime: "2026-07-21 09:00:00", end_datetime: "2026-07-21 09:30:00",
                            id_users_provider: users(:zane).id, id_services: services(:haircut).id,
                            status: "Booked" }
      }
    end
    assert_equal true, response.parsed_body["success"]
  end

  test "save_appointment stores the service colour on the appointment" do
    login_admin
    services(:haircut).update!(color: "#abe9a4")
    appointment = save_typed_customer({ name: "Col Our", email: "colour@example.org" })
    assert_equal "#abe9a4", appointment.color
  end

  def save_typed_customer(customer_data)
    post "/calendar/save_appointment", params: {
      customer_data: customer_data,
      appointment_data: { start_datetime: "2026-07-21 09:00:00", end_datetime: "2026-07-21 09:30:00",
                          id_users_provider: users(:zane).id, id_services: services(:haircut).id,
                          status: "Booked" }
    }
    assert_equal true, response.parsed_body["success"]
    Appointment.appointments.order(:id).last
  end

  test "save_appointment reuses a customer with the same name and phone" do
    login_admin
    assert_no_difference "User.customers.count" do
      appointment = save_typed_customer(name: "jx", phone_number: "07700 900321")
      assert_equal users(:jx).id, appointment.id_users_customer
    end
  end

  test "save_appointment gives a different name on the same contact its own record" do
    login_admin
    assert_difference "User.customers.count", 1 do
      appointment = save_typed_customer(name: "JX Partner", phone_number: "+447700900321")
      assert_not_equal users(:jx).id, appointment.id_users_customer
    end
  end

  test "save_appointment gives a different name on the same email its own record" do
    login_admin
    assert_difference "User.customers.count", 1 do
      appointment = save_typed_customer(name: "Someone Else", email: "j@example.org")
      assert_not_equal users(:jx).id, appointment.id_users_customer
    end
  end

  test "save_appointment keeps the phone a matched customer already has" do
    login_admin
    appointment = save_typed_customer(name: "JX", email: "j@example.org", phone_number: "+447700900555",
                                      city: "Leeds")
    jx = users(:jx).reload
    assert_equal jx.id, appointment.id_users_customer
    assert_equal "+447700900321", jx.phone_number
    assert_equal "Leeds", jx.city
  end

  test "save_appointment reports conflicts unless forced" do
    login_admin
    conflicting = { start_datetime: "2026-07-20 10:15:00", end_datetime: "2026-07-20 10:45:00",
                    id_users_provider: users(:zane).id, id_services: services(:haircut).id,
                    id_users_customer: users(:jx).id }

    post "/calendar/save_appointment", params: { appointment_data: conflicting }
    body = response.parsed_body
    assert_equal false, body["success"]
    assert_equal true, body["conflict"]

    assert_difference "Appointment.appointments.count", 1 do
      post "/calendar/save_appointment", params: { appointment_data: conflicting, force_save: true }
    end
    assert_equal true, response.parsed_body["success"]
  end

  test "save_appointment ignores the location unless appointments include locations" do
    login_admin
    data = { start_datetime: "2026-07-21 09:00:00", end_datetime: "2026-07-21 09:30:00",
             id_users_provider: users(:zane).id, id_services: services(:haircut).id,
             id_users_customer: users(:jx).id, status: "Booked", location: "Back room" }

    post "/calendar/save_appointment", params: { appointment_data: data }
    assert_equal true, response.parsed_body["success"]
    assert_predicate Appointment.find(response.parsed_body["id"]).location, :blank?

    Setting.set("appointments_include_locations", "1")
    post "/calendar/save_appointment", params: { appointment_data: data, force_save: true }
    assert_equal "Back room", Appointment.find(response.parsed_body["id"]).location
  ensure
    Setting.set("appointments_include_locations", "0")
  end

  test "save_appointment ignores the meeting link unless appointments include meeting links" do
    login_admin
    data = { start_datetime: "2026-07-21 09:00:00", end_datetime: "2026-07-21 09:30:00",
             id_users_provider: users(:zane).id, id_services: services(:haircut).id,
             id_users_customer: users(:jx).id, status: "Booked", meeting_link: "https://meet.example.org/abc" }

    post "/calendar/save_appointment", params: { appointment_data: data }
    assert_equal true, response.parsed_body["success"]
    assert_predicate Appointment.find(response.parsed_body["id"]).meeting_link, :blank?

    Setting.set("appointments_include_meeting_links", "1")
    post "/calendar/save_appointment", params: { appointment_data: data, force_save: true }
    assert_equal "https://meet.example.org/abc", Appointment.find(response.parsed_body["id"]).meeting_link
  ensure
    Setting.set("appointments_include_meeting_links", "0")
  end

  test "delete_appointment destroys the appointment" do
    login_admin
    assert_difference "Appointment.appointments.count", -1 do
      post "/calendar/delete_appointment", params: {
        appointment_id: appointments(:upcoming).id, cancellation_reason: "test"
      }
    end
    assert_equal true, response.parsed_body["success"]
  end

  test "delete_appointment refuses a stylist while cancel_appointment serves them" do
    login_provider
    assert_no_difference "Appointment.appointments.count" do
      post "/calendar/delete_appointment", params: { appointment_id: appointments(:upcoming).id, cancellation_reason: "test" }
    end
    assert_equal false, response.parsed_body["success"]
    post "/calendar/cancel_appointment", params: { appointment_id: appointments(:upcoming).id, cancellation_reason: "test" }
    assert_equal true, response.parsed_body["success"]
  end

  test "the calendar and list pages tell the scripts whether the user may delete" do
    login_provider
    get "/calendar"
    assert_match(/"delete_access":false/, response.body)
    get "/appointments"
    assert_match(/"delete_access":false/, response.body)
    login_admin
    get "/calendar"
    assert_match(/"delete_access":true/, response.body)
  end

  test "cancel_appointment keeps the row with the cancelled status" do
    login_admin
    assert_no_difference "Appointment.appointments.count" do
      post "/calendar/cancel_appointment", params: {
        appointment_id: appointments(:upcoming).id, cancellation_reason: "test"
      }
    end
    assert_equal true, response.parsed_body["success"]
    assert_equal "Cancelled", appointments(:upcoming).reload.status
  end

  test "unavailability save and delete round trip" do
    login_admin
    post "/calendar/save_unavailability", params: {
      unavailability: { start_datetime: "2026-07-21 12:00:00", end_datetime: "2026-07-21 13:00:00",
                        id_users_provider: users(:zane).id, notes: "Lunch" }
    }
    assert_equal true, response.parsed_body["success"]

    record = Appointment.unavailabilities.order(:id).last
    assert_equal "Lunch", record.notes

    post "/calendar/delete_unavailability", params: { unavailability_id: record.id }
    assert_equal true, response.parsed_body["success"]
    assert_nil Appointment.find_by(id: record.id)
  end

  test "working plan exception save requires users edit privilege" do
    login_provider
    post "/calendar/save_working_plan_exception", params: {
      provider_id: users(:zane).id,
      working_plan_exception: { startDate: "2026-07-25", endDate: "2026-07-25",
                                startTime: "10:00", endTime: "14:00", breaks: [] }
    }
    assert_equal false, response.parsed_body["success"]

    login_admin
    assert_difference "WorkingPlanException.count", 1 do
      post "/calendar/save_working_plan_exception", params: {
        provider_id: users(:zane).id,
        working_plan_exception: { startDate: "2026-07-25", endDate: "2026-07-25",
                                  startTime: "10:00", endTime: "14:00", breaks: [] }
      }
    end
    body = response.parsed_body
    assert_equal true, body["success"]

    post "/calendar/delete_working_plan_exception", params: { exception_id: body["id"], provider_id: users(:zane).id }
    assert_equal true, response.parsed_body["success"]
  end

  test "a working plan exception with a break posted as a form keeps the booking engine working" do
    login_admin
    date = Date.current + 7
    post "/calendar/save_working_plan_exception", params: {
      provider_id: users(:zane).id,
      working_plan_exception: { startDate: date.to_s, endDate: date.to_s, startTime: "10:00", endTime: "14:00",
                                breaks: { "0" => { start: "12:00", end: "12:30" } } }
    }
    assert_equal true, response.parsed_body["success"]
    exception = WorkingPlanException.find(response.parsed_body["id"])
    assert_equal [ { "start" => "12:00", "end" => "12:30" } ], exception.break_list

    hours = Availability::Engine.new.available_hours(date.to_s, services(:haircut), users(:zane))
    assert_includes hours, "10:00"
    assert_not_includes hours, "12:00"
  end

  test "provider cannot manage another providers events" do
    login_provider
    post "/calendar/save_unavailability", params: {
      unavailability: { start_datetime: "2026-07-21 12:00:00", end_datetime: "2026-07-21 13:00:00",
                        id_users_provider: 999_999 }
    }
    assert_response :forbidden
  end

  test "provider sees only own events in calendar feeds" do
    login_provider
    post "/calendar/get_calendar_appointments", params: {
      record_id: "all", start_date: "2026-07-19", end_date: "2026-07-21"
    }
    body = response.parsed_body
    assert body["appointments"].all? { |a| a["id_users_provider"] == users(:zane).id }
  end

  test "a provider colour is saved from the form and sent with calendar appointments" do
    login_admin
    get "/providers/#{users(:zane).id}/edit"
    assert_select ".color-selection input[name='provider[color]']"
    patch "/providers/#{users(:zane).id}", params: { provider: { color: "#eb8687" } }
    assert_equal "#eb8687", users(:zane).reload.color

    post "/calendar/get_calendar_appointments", params: {
      record_id: users(:zane).id, filter_type: "provider", start_date: "2026-07-19", end_date: "2026-07-21"
    }
    assert_equal "#eb8687", response.parsed_body["appointments"].first["provider"]["color"]
    get "/calendar"
    assert_select "#calendar-legend"
  end

  test "calendar unavailabilities carry their type and the other stylists of their group" do
    login_admin
    lunch = appointments(:lunch_block)
    lunch.update!(unavailability_type: unavailability_types(:meeting), unavailability_group: "g1")
    post "/calendar/get_calendar_appointments", params: { record_id: users(:zane).id, start_date: "2026-07-20", end_date: "2026-07-21", filter_type: "provider" }
    assert_response :success
    row = response.parsed_body["unavailabilities"].first
    assert_equal "Meeting", row.dig("unavailability_type", "name")
    assert_equal "#7cbae8", row.dig("unavailability_type", "color")
    assert_equal [], row["group_providers"]
  end
end
