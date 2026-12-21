# frozen_string_literal: true

class PolulateDownloadFlagChangedAt < ActiveRecord::Migration[8.0]
  def up
    StashEngine::User.where(downloads_blocked: true, created_at: '2026-12-14'.to_datetime.beginning_of_day..).each do |user|
      user.update_column(:downloads_blocked_changed_at, user.created_at)
    end
  end

  def down
    # raise ActiveRecord::IrreversibleMigration
  end
end
