class CreateBlockedIps < ActiveRecord::Migration[8.0]
  def change
    create_table :blocked_ips do |t|
      t.string :ip
      t.string :reason
      t.boolean :enabled, default: true

      t.timestamps
    end
  end
end
