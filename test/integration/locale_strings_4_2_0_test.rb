require "test_helper"

# Every locale carries the 4.2.0 strings (the bounce line in the Inbox).
class LocaleStrings420Test < ActionDispatch::IntegrationTest
  KEYS = %w[messages_bounced].freeze

  test "the 4.2.0 strings exist in every locale" do
    I18n.available_locales.each do |locale|
      KEYS.each do |key|
        assert I18n.t("ea.#{key}", locale: locale, fallback: false, default: nil).present?, "missing ea.#{key} in #{locale}"
      end
    end
    assert_equal "Could not deliver to {address}", I18n.t("ea.messages_bounced", locale: :en)
  end
end
