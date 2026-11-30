require "test_helper"

# Every locale carries the 4.0.0 strings (the appointment dialog's free slot
# picker) and has dropped the 3.9.0 slot pick notice.
class LocaleStrings400Test < ActionDispatch::IntegrationTest
  KEYS = %w[free_times no_free_times_on_day other_time free_days_marked pick_a_free_time].freeze

  test "the 4.0.0 strings exist in every locale and the slot pick notice is gone" do
    I18n.available_locales.each do |locale|
      KEYS.each do |key|
        assert I18n.t("ea.#{key}", locale: locale, fallback: false, default: nil).present?, "missing ea.#{key} in #{locale}"
      end
      assert_nil I18n.t("ea.book_again_pick_slot", locale: locale, fallback: false, default: nil), "ea.book_again_pick_slot left in #{locale}"
    end
    assert_equal "Free times", I18n.t("ea.free_times", locale: :en)
    assert_equal "No free times on this day", I18n.t("ea.no_free_times_on_day", locale: :en)
    assert_equal "Other time", I18n.t("ea.other_time", locale: :en)
    assert_equal "Days with a free slot for this length are marked.", I18n.t("ea.free_days_marked", locale: :en)
    assert_equal "Pick a free time", I18n.t("ea.pick_a_free_time", locale: :en)
  end
end
