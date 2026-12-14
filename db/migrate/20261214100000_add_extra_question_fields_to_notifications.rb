# Customer answered an extra question: which questions a template sends for
# (a JSON list of question numbers, null for all) and the shortest answer that
# sends.
class AddExtraQuestionFieldsToNotifications < ActiveRecord::Migration[8.1]
  def change
    add_column :notifications, :question_fields, :text
    add_column :notifications, :min_answer_length, :integer
  end
end
