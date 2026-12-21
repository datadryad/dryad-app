class AddDownloadFlagChangedAt < ActiveRecord::Migration[8.0]
  def change
    add_column :stash_engine_users, :downloads_blocked_changed_at, :datetime, default: nil
  end
end
