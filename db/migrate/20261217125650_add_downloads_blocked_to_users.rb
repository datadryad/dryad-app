class AddDownloadsBlockedToUsers < ActiveRecord::Migration[8.0]
  def change
    add_column :stash_engine_users, :downloads_blocked, :boolean, default: false
  end
end
