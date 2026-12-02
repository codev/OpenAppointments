require "test_helper"

# Every locale carries the 4.2.0 strings (the bounce line in the Inbox, the
# delete warning on the Delete Appointment dialog).
class LocaleStrings420Test < ActionDispatch::IntegrationTest
  KEYS = %w[messages_bounced delete_instead_of_cancel_warning].freeze

  test "the 4.2.0 strings exist in every locale" do
    I18n.available_locales.each do |locale|
      KEYS.each do |key|
        assert I18n.t("ea.#{key}", locale: locale, fallback: false, default: nil).present?, "missing ea.#{key} in #{locale}"
      end
    end
    assert_equal "Could not deliver to {address}", I18n.t("ea.messages_bounced", locale: :en)
    assert_equal "Deleting instead of cancelling will delete the appointment from the calendar and the client's history",
                 I18n.t("ea.delete_instead_of_cancel_warning", locale: :en)
  end
end
