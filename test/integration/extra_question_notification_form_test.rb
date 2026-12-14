require "test_helper"

# Messages > Notifications: the "Customer answered an extra question" event has
# a tick box per shown question and a minimum answer length.
class ExtraQuestionNotificationFormTest < ActionDispatch::IntegrationTest
  KEYS = %w[notification_event_extra_question_answered notification_questions notification_questions_hint
            notification_min_answer_length_before notification_min_answer_length_after
            notification_min_answer_length_hint].freeze

  setup do
    Setting.set("display_custom_field_1", "1")
    Setting.set("label_custom_field_1", "Pronoun")
    Setting.set("display_custom_field_2", "1")
    Setting.set("label_custom_field_2", "Access needs")
    Setting.set("display_custom_field_3", "0")
    post "/login/validate", params: { username: "administrator", password: "administrator1" }
  end

  test "the strings exist in every locale" do
    I18n.available_locales.each do |locale|
      KEYS.each do |key|
        assert I18n.t("ea.#{key}", locale: locale, fallback: false, default: nil).present?, "missing ea.#{key} in #{locale}"
      end
    end
    assert_equal "Customer answered an extra question", I18n.t("ea.notification_event_extra_question_answered", locale: :en)
    assert_equal "Only send notification if answer is", I18n.t("ea.notification_min_answer_length_before", locale: :en)
    assert_equal "characters or more", I18n.t("ea.notification_min_answer_length_after", locale: :en)
  end

  test "a new notification offers the event with every shown question ticked" do
    get "/messages_notifications", params: { new: 1 }
    panel = ".notification-panel[data-id='']"
    assert_select "#{panel} select[name='notification[event]'] option[value=extra_question_answered]", text: "Customer answered an extra question"
    assert_select "#{panel} [data-visible-when='event=extra_question_answered']" do
      assert_select "input[type=checkbox][name='notification[question_fields][]'][checked]", count: 2
      assert_select "label", text: "Pronoun"
      assert_select "label", text: "Access needs"
      assert_select "input[type=number][name='notification[min_answer_length]'][min='0']"
      assert_select "label", text: /Only send notification if answer is/
    end
  end

  test "the ticked questions and the minimum length are saved and shown again" do
    post "/messages_notifications/save", params: { form: "1", notification: {
      title: "Access alert", event: "extra_question_answered", audiences: [ "", "provider" ], channels: [ "", "email" ],
      question_fields: [ "", "2" ], min_answer_length: "4", short_text: "S", long_text: "{{New Answers}}"
    } }
    notification = Notification.find_by!(title: "Access alert")
    assert_equal [ %w[2], 4 ], [ notification.question_fields, notification.min_answer_length ]

    get "/messages_notifications"
    panel = ".notification-panel[data-id='#{notification.id}']"
    assert_select "#{panel} input[name='notification[question_fields][]'][value='2'][checked]"
    assert_select "#{panel} input[name='notification[question_fields][]'][value='1']:not([checked])"
    assert_select "#{panel} input[name='notification[min_answer_length]'][value='4']"

    post "/messages_notifications/save", params: { form: "1", notification: {
      id: notification.id, title: "Access alert", event: "extra_question_answered", question_fields: [ "" ], min_answer_length: ""
    } }
    assert_equal [ [], nil ], [ notification.reload.question_fields, notification.min_answer_length ]
  end

  test "other events keep the question settings they had" do
    notification = Notification.create!(title: "Alert", event: "extra_question_answered", question_fields: %w[2], min_answer_length: 3)
    post "/messages_notifications/save", params: { notification: { id: notification.id, title: "Alert 2", event: "extra_question_answered" } }
    assert_equal [ "Alert 2", %w[2], 3 ], [ notification.reload.title, notification.question_fields, notification.min_answer_length ]
  end
end
