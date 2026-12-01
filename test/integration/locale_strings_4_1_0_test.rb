require "test_helper"

# Every locale carries the 4.1.0 strings (the busy time dialog's free slot
# picker: the team hint, the overlap tick box and the tick-a-stylist hint).
class LocaleStrings410Test < ActionDispatch::IntegrationTest
  KEYS = %w[free_days_marked_team allow_overlap unavailability_pick_stylist_first].freeze

  test "the 4.1.0 strings exist in every locale" do
    I18n.available_locales.each do |locale|
      KEYS.each do |key|
        assert I18n.t("ea.#{key}", locale: locale, fallback: false, default: nil).present?, "missing ea.#{key} in #{locale}"
      end
    end
    assert_equal "Days with a time free for everyone ticked are marked.", I18n.t("ea.free_days_marked_team", locale: :en)
    assert_equal "Allow overlapping with existing appointments", I18n.t("ea.allow_overlap", locale: :en)
    assert_equal "Tick at least one stylist to set the time.", I18n.t("ea.unavailability_pick_stylist_first", locale: :en)
  end
end
