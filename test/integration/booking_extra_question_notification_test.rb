require "test_helper"

# A booking that fills in a new answer to an extra question sends the
# "Customer answered an extra question" notification to the stylist.
class BookingExtraQuestionNotificationTest < ActionDispatch::IntegrationTest
  include ActiveSupport::Testing::TimeHelpers

  DATE = "2026-07-20".freeze # Monday; appointments(:upcoming) holds 10:00

  setup do
    Setting.set("display_email", "1")
    Setting.set("display_custom_field_2", "1")
    Setting.set("label_custom_field_2", "Access needs")
    Notification.create!(title: "Extra question answered", event: "extra_question_answered", audiences: %w[provider],
                         channels: %w[email], short_text: "{{Customer Name}} answered", long_text: "{{New Answers}}")
  end

  def register(customer, time: "11:00")
    travel_to(Time.new(2026, 7, 10, 12, 0, 0)) do
      post "/booking/register", params: {
        form: "1", service_id: services(:haircut).id, provider_id: users(:zane).id, date: DATE, time: time,
        appointment: { id_services: services(:haircut).id, id_users_provider: users(:zane).id,
                       start_datetime: "#{DATE} #{time}:00" },
        customer: customer
      }
    end
    assert_response :redirect
  end

  def alerts = Message.outgoing.where(notification: Notification.find_by!(event: "extra_question_answered"))

  test "a new customer's answer is sent to the stylist" do
    register({ name: "Nova Newcomer", email: "nova@example.org", custom_field_2: "Larger chair please" })
    alert = alerts.sole
    assert_equal users(:zane).email, alert.to_address
    assert_equal "Nova Newcomer answered", alert.subject
    assert_includes alert.body, "Access needs: Larger chair please"
    assert_equal Appointment.order(:id).last.id, alert.appointment_id
  end

  test "an existing customer filling in a blank answer sends, booking again with it on record does not" do
    users(:jx).update!(custom_field_2: nil)
    register({ name: "JX", email: users(:jx).email, custom_field_2: "Step free access" })
    assert_includes alerts.sole.body, "Access needs: Step free access"

    register({ name: "JX", email: users(:jx).email, custom_field_2: "Step free access" }, time: "12:00")
    assert_equal 1, alerts.count
  end

  test "a booking without an answer sends nothing" do
    register({ name: "Nova Newcomer", email: "nova@example.org", custom_field_2: "" })
    assert_empty alerts
  end
end
