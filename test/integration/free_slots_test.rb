require "test_helper"

# GET /appointments/free: the event dialogs' free slot lookup. Days of a month
# with a gap for the length, or the free start times of one day, from the
# stylists' diaries alone (no public notice or future booking limits). Several
# stylists: a time counts when every one of them is free.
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
    get "/appointments/free", params: { provider_ids: [ @zane.id ], service_id: services(:haircut).id, duration: 30 }.merge(params)
    response.parsed_body
  end

  # A second stylist on Zane's plan, no Wednesdays either.
  def other_stylist
    other = User.create!(name: "Other", email: "other@example.org", role: @zane.role, timezone: "Europe/London")
    other.create_settings!(username: "other", password: Passwords.hash("stylistpass1"), working_plan: @zane.settings.working_plan)
    other
  end

  def busy(provider, from, to, group: nil)
    Appointment.create!(provider: provider, is_unavailability: true, unavailability_group: group,
                        start_datetime: from, end_datetime: to)
  end

  test "a month lists the days with a gap for the length, the full working days, and leaves past and closed days out" do
    login "administrator", "administrator1"
    busy(@zane, Time.new(2026, 7, 21, 9, 0, 0), Time.new(2026, 7, 21, 18, 0, 0))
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

  test "without a service the step is 15 minutes" do
    login "administrator", "administrator1"
    travel_to Time.utc(2026, 7, 1, 10, 0) do
      assert_equal %w[09:00 10:30 10:45 11:00 13:00 13:15 13:30 15:00 15:15 15:30 15:45 16:00 16:15 16:30 16:45 17:00],
                   free(date: "2026-07-20", duration: 60, service_id: "")["hours"]
    end
  end

  test "several stylists: a day's times are those free for every one of them" do
    other = other_stylist
    # Zane: 10:00-10:30 appointment and the 14:30-15:00 break. Other: busy until 13:00.
    busy(other, Time.new(2026, 7, 20, 9, 0, 0), Time.new(2026, 7, 20, 13, 0, 0))
    login "administrator", "administrator1"
    travel_to Time.utc(2026, 7, 1, 10, 0) do
      assert_equal %w[13:00 13:15 13:30 13:45 14:00 15:00 15:15 15:30 15:45 16:00 16:15 16:30 16:45 17:00 17:15 17:30],
                   free(date: "2026-07-20", provider_ids: [ @zane.id, other.id ], service_id: "")["hours"]
    end
  end

  test "several stylists: a day is free with a common time, full when they all work without one, closed when any is off" do
    other = other_stylist
    busy(other, Time.new(2026, 7, 20, 9, 0, 0), Time.new(2026, 7, 20, 13, 0, 0)) # Zane free after 13:00 too
    busy(other, Time.new(2026, 7, 21, 9, 0, 0), Time.new(2026, 7, 21, 13, 0, 0)) # the rest of the day Zane is busy
    busy(@zane, Time.new(2026, 7, 21, 13, 0, 0), Time.new(2026, 7, 21, 18, 0, 0))
    WorkingPlanException.create!(provider: other, start_date: "2026-07-23", end_date: "2026-07-23") # Other off on the Thursday
    login "administrator", "administrator1"
    travel_to Time.utc(2026, 7, 1, 10, 0) do
      body = free(month: "2026-07", provider_ids: [ @zane.id, other.id ], service_id: "")
      assert_response :success
      assert_includes body["free"], "2026-07-20"
      assert_equal [ "2026-07-21" ], body["full"]
      assert_not_includes body["free"], "2026-07-23"
      assert_not_includes body["free"], "2026-07-22", "a Wednesday, both closed"
    end
  end

  test "the appointment being edited keeps its own slot" do
    login "administrator", "administrator1"
    travel_to Time.utc(2026, 7, 1, 10, 0) do
      assert_not_includes free(date: "2026-07-20")["hours"], "10:00"
      assert_includes free(date: "2026-07-20", exclude: appointments(:upcoming).id)["hours"], "10:00"
    end
  end

  test "a team busy time being edited keeps its own slot for every stylist in the group" do
    other = other_stylist
    group = SecureRandom.uuid
    mine = busy(@zane, Time.new(2026, 7, 20, 11, 0, 0), Time.new(2026, 7, 20, 12, 0, 0), group: group)
    busy(other, Time.new(2026, 7, 20, 11, 0, 0), Time.new(2026, 7, 20, 12, 0, 0), group: group)
    login "administrator", "administrator1"
    travel_to Time.utc(2026, 7, 1, 10, 0) do
      assert_not_includes free(date: "2026-07-20", provider_ids: [ @zane.id, other.id ], service_id: "", duration: 60)["hours"], "11:00"
      assert_includes free(date: "2026-07-20", provider_ids: [ @zane.id, other.id ], service_id: "", duration: 60, exclude: mine.id)["hours"], "11:00"
    end
  end

  test "a stylist sees their own diary only" do
    other = User.create!(name: "Nico", email: "nico@example.org", role: Role.find_by!(slug: Role::PROVIDER))
    login "janedoe", "janedoe1"
    travel_to Time.utc(2026, 7, 1, 10, 0) do
      free(date: "2026-07-20")
      assert_response :success
      free(date: "2026-07-20", provider_ids: [ other.id ])
      assert_response :forbidden
      free(date: "2026-07-20", provider_ids: [ @zane.id, other.id ])
      assert_response :forbidden
    end
  end

  test "a missing length, stylist or an unreadable date is a bad request" do
    login "administrator", "administrator1"
    free(date: "2026-07-20", duration: "")
    assert_response :bad_request
    free(date: "2026-07-20", provider_ids: [])
    assert_response :bad_request
    free(date: "20/07/2026")
    assert_response :bad_request
    free(month: "July")
    assert_response :bad_request
    get "/appointments/free", params: { provider_ids: [ @zane.id ], duration: 30 }
    assert_response :bad_request
  end
end
