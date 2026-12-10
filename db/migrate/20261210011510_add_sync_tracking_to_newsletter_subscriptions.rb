class AddSyncTrackingToNewsletterSubscriptions < ActiveRecord::Migration[8.1]
  def change
    add_column :newsletter_subscriptions, :last_synced_at, :timestamptz
    add_column :newsletter_subscriptions, :sync_status, :string, default: 'never_synced', null: false

    add_index :newsletter_subscriptions, :sync_status

    # Check constraint for valid sync statuses
    execute <<-SQL
      ALTER TABLE newsletter_subscriptions
      ADD CONSTRAINT newsletter_subscriptions_sync_status_check
      CHECK (sync_status IN ('never_synced', 'synced', 'failed', 'pending'));
    SQL
  end
end
