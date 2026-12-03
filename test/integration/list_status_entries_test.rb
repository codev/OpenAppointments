require "test_helper"

# The List fades a No Show entry like a cancellation, with the popover data
# a No Show entry needs; the status is named in the title.
class ListStatusEntriesTest < ActionDispatch::IntegrationTest
  test "a No Show entry is a faded popover button naming the status" do
    monday = Date.current.next_occurring(:monday)
    Appointment.create!(provider: users(:zane), customer: users(:jx), service: services(:haircut),
                        start_datetime: monday.to_time.change(hour: 11), end_datetime: monday.to_time.change(hour: 11, min: 30),
                        status: "No Show", notes: "Did not come")
    post "/login/validate", params: { username: "administrator", password: "administrator1" }
    get "/appointments", params: { date: monday.to_s }
    assert_response :success
    assert_select "button.day-entry.day-entry-no_show[data-event]", text: /JX - Trim Cut \(No Show\)/ do
      assert_select ".day-entry-answers", text: /Did not come/
    end
  end
end
