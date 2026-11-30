require "test_helper"

# Customers imported from 10to8 arrived with no language; the fill gives them
# the default so the appointment dialog no longer insists on one.
class FillBlankUserLanguagesTest < ActiveSupport::TestCase
  MIGRATION = Rails.root.glob("db/migrate/*_fill_blank_user_languages.rb").first

  def migrate
    require MIGRATION
    ActiveRecord::Migration.suppress_messages { FillBlankUserLanguages.new.up }
  end

  test "blank languages become the default language and set ones are kept" do
    Setting.set("default_language", "english")
    users(:jx).update_columns(language: nil)
    users(:zane).update_columns(language: "")
    users(:admin).update_columns(language: "german")

    migrate

    assert_equal "english", users(:jx).reload.language
    assert_equal "english", users(:zane).reload.language
    assert_equal "german", users(:admin).reload.language
  end
end
