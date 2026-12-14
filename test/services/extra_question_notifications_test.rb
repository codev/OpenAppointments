require "test_helper"

# Customer answered an extra question: a new answer filled in on the booking
# page notifies the ticked audiences, for the ticked questions, when the answer
# is long enough.
class ExtraQuestionNotificationsTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    Setting.set("display_custom_field_1", "1")
    Setting.set("label_custom_field_1", "Pronoun")
    Setting.set("display_custom_field_2", "1")
    Setting.set("label_custom_field_2", "Access needs")
    @customer = users(:jx)
    @appointment = appointments(:upcoming)
    @notification = Notification.create!(
      title: "Extra question answered", event: "extra_question_answered", audiences: %w[provider],
      channels: %w[email], short_text: "{{Customer Name}} answered a question",
      long_text: "{{Customer Name}}, {{Appointment Date}}:\n{{New Answers}}"
    )
  end

  def answered(answers)
    Notifications.extra_questions_answered(@customer, answers, appointment: @appointment)
  end

  test "the event has its own trigger and the token is listed" do
    assert_includes Notification::EVENTS, "extra_question_answered"
    assert_equal [ @notification ], Notification.for_trigger(:extra_question_answered).to_a
    assert_includes Messaging::Template::TOKENS, "New Answers"
  end

  test "the stylist gets the new answers under the question labels" do
    assert_enqueued_jobs 1, only: MessageDeliveryJob do
      answered("custom_field_2" => "Larger chair please")
    end
    message = Message.outgoing.sole
    assert_equal [ "provider", @appointment.provider.email, "email" ], [ message.audience, message.to_address, message.channel ]
    assert_equal "JX answered a question", message.subject
    assert_includes message.body, "Access needs: Larger chair please"
    assert_not_includes message.body, "Pronoun"
    assert_equal [ @customer.id, @appointment.id, @notification.id ],
                 [ message.customer_id, message.appointment_id, message.notification_id ]
  end

  test "the customer audience is never told about their own answer" do
    @notification.update!(audiences: %w[customer])
    answered("custom_field_2" => "Larger chair please")
    assert_empty Message.outgoing
  end

  test "nothing is sent without a new answer" do
    answered({})
    answered("custom_field_2" => "  ")
    assert_empty Message.outgoing
  end

  test "only the ticked questions send, and every question is ticked until some are chosen" do
    assert_equal %w[1 2 3 4 5], @notification.question_numbers
    @notification.update!(question_fields: %w[2])
    answered("custom_field_1" => "they/them")
    assert_empty Message.outgoing

    answered("custom_field_1" => "they/them", "custom_field_2" => "Step free access")
    body = Message.outgoing.sole.body
    assert_includes body, "Access needs: Step free access"
    assert_not_includes body, "they/them"
  end

  test "answers shorter than the minimum length are left out" do
    @notification.update!(min_answer_length: 4)
    answered("custom_field_2" => " N/A ")
    answered("custom_field_2" => "no")
    assert_empty Message.outgoing

    answered("custom_field_1" => "she", "custom_field_2" => "Quiet appointment")
    body = Message.outgoing.sole.body
    assert_includes body, "Access needs: Quiet appointment"
    assert_not_includes body, "Pronoun"
  end

  test "a question that is not shown on the booking page does not send" do
    Setting.set("display_custom_field_2", "0")
    answered("custom_field_2" => "Larger chair please")
    assert_empty Message.outgoing
  end

  test "the minimum length must not be negative" do
    @notification.min_answer_length = -1
    assert_not @notification.valid?
  end
end
