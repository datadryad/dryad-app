class AddDownloadIndexes < ActiveRecord::Migration[8.0]
  def change
    add_index :downloads, :user_id unless index_exists?(:downloads, :user_id)
    add_index :downloads, :file_id unless index_exists?(:downloads, :file_id)
    add_index :downloads, :resource_id unless index_exists?(:downloads, :resource_id)
    add_index :downloads, :ip unless index_exists?(:downloads, :ip)
    add_index :downloads, :created_at unless index_exists?(:downloads, :created_at)
  end
end
