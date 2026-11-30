require "test_helper"

# GET /appointments/free: the appointment dialog's free slot lookup. Days of a
# month with a gap for the length, or the free start times of one day, from the
# stylist's diary alone (no public notice or future booking limits).
class FreeSlotsTest < ActionDispatch::IntegrationTest
  setup do
    @zane = users(:zane)
    Setting.set("book_advance_timeout", "1440")
    Setting.set("future_booking_limit", "0")
    Setting.set("default_timezone", "Europe/London")
  end

  def login(username, password)
    post "/login/validate", params: { username: username, password: password }
  end

  def free(**params)
    get "/appointments/free", params: { provider_id: @zane.id, service_id: services(:haircut).id, duration: 30 }.merge(params)
    response.parsed_body
  end

  test "a month lists the days with a gap for the length, the full working days, and leaves past and closed days out" do
    login "administrator", "administrator1"
    Appointment.create!(provider: @zane, service: services(:haircut), customer: users(:jx), is_unavailability: true,
                        start_datetime: Time.new(2026, 7, 21, 9, 0, 0), end_datetime: Time.new(2026, 7, 21, 18, 0, 0))
    travel_to Time.utc(2026, 7, 10, 10, 0) do # a Friday
      body = free(month: "2026-07")
      assert_response :success
      assert_includes body["free"], "2026-07-10"
      assert_includes body["free"], "2026-07-20"
      assert_includes body["free"], "2026-07-31"
      assert_not_includes body["free"], "2026-07-09", "yesterday"
      assert_not_includes body["free"], "2026-07-22", "a Wednesday, closed"
      assert_not_includes body["free"], "2026-07-21", "busy all day"
      assert_equal [ "2026-07-21" ], body["full"]
    end
  end

  test "a day lists the free start times for the length at the service's step, whatever the public limits" do
    login "administrator", "administrator1"
    travel_to Time.utc(2026, 7, 1, 10, 0) do
      assert_equal %w[09:00 09:15 09:30 10:30 10:45 11:00 11:15 11:30 13:00 13:15 13:30 13:45 14:00
                      15:00 15:15 15:30 15:45 16:00 16:15 16:30 16:45 17:00 17:15 17:30], free(date: "2026-07-20")["hours"]
      assert_equal %w[15:00], free(date: "2026-07-20", duration: 180)["hours"]
      assert_equal %w[09:00 10:30 11:00 13:00 13:30 15:00 15:30 16:00 16:30 17:00],
                   free(date: "2026-07-20", duration: 60, service_id: services(:group_session).id)["hours"]
    end
  end

  test "the appointment being edited keeps its own slot" do
    login "administrator", "administrator1"
    travel_to Time.utc(2026, 7, 1, 10, 0) do
      assert_not_includes free(date: "2026-07-20")["hours"], "10:00"
      assert_includes free(date: "2026-07-20", exclude: appointments(:upcoming).id)["hours"], "10:00"
    end
  end

  test "a stylist sees their own diary only" do
    other = User.create!(name: "Nico", email: "nico@example.org", role: Role.find_by!(slug: Role::PROVIDER))
    login "janedoe", "janedoe1"
    travel_to Time.utc(2026, 7, 1, 10, 0) do
      free(date: "2026-07-20")
      assert_response :success
      free(date: "2026-07-20", provider_id: other.id)
      assert_response :forbidden
    end
  end

  test "a missing length or an unreadable date is a bad request" do
    login "administrator", "administrator1"
    free(date: "2026-07-20", duration: "")
    assert_response :bad_request
    free(date: "20/07/2026")
    assert_response :bad_request
    free(month: "July")
    assert_response :bad_request
    get "/appointments/free", params: { provider_id: @zane.id, duration: 30 }
    assert_response :bad_request
  end
end
