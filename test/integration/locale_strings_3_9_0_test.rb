require "test_helper"

# Every locale carries the 3.9.0 strings.
class LocaleStrings390Test < ActionDispatch::IntegrationTest
  KEYS = %w[book_again book_again_pick_slot].freeze
  PLACEHOLDERS = { "book_again_pick_slot" => %w[{{name}}] }.freeze

  test "the 3.9.0 strings exist in every locale" do
    I18n.available_locales.each do |locale|
      KEYS.each do |key|
        value = I18n.t("ea.#{key}", locale: locale, fallback: false, default: nil)
        assert value.present?, "missing ea.#{key} in #{locale}"
        PLACEHOLDERS.fetch(key, []).each { |token| assert_includes value, token, "ea.#{key} in #{locale} lost #{token}" }
      end
    end
    assert_equal "Book again", I18n.t("ea.book_again", locale: :en)
  end
end
