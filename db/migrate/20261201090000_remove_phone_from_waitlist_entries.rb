# The waiting list is email only.
class RemovePhoneFromWaitlistEntries < ActiveRecord::Migration[8.1]
  def change
    remove_column :waitlist_entries, :phone, :string
  end
end
