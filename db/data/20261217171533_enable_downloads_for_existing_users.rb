# frozen_string_literal: true

class EnableDownloadsForExistingUsers < ActiveRecord::Migration[8.0]
  def up
    StashEngine::User.update_all(downloads_blocked: false)
  end

  def down
    # raise ActiveRecord::IrreversibleMigration
  end
end
