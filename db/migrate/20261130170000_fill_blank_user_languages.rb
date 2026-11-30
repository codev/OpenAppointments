# Users imported from 10to8 arrived with no language, which made the
# appointment dialog insist on one; they take the default language.
class FillBlankUserLanguages < ActiveRecord::Migration[8.1]
  def up
    User.where(language: [ nil, "" ]).update_all(language: Setting.get("default_language", "english"))
  end

  def down; end
end
