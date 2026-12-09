class CreateNewsletterConsentEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :newsletter_consent_events do |t|
      t.references :newsletter_subscription, null: false, foreign_key: true, index: true
      t.string :event_type, null: false, limit: 30
      t.timestamptz :event_timestamp, null: false, default: -> { 'CURRENT_TIMESTAMP' }
      t.string :source, null: false, limit: 30
      t.string :consent_version, limit: 20
      t.jsonb :evidence_metadata
      t.references :actor, foreign_key: { to_table: :users }, null: true, index: true
      t.timestamps
    end

    add_index :newsletter_consent_events, :event_type
    add_index :newsletter_consent_events, :event_timestamp

    # Check constraints
    execute <<-SQL
      ALTER TABLE newsletter_consent_events
      ADD CONSTRAINT newsletter_consent_events_event_type_check
      CHECK (event_type IN ('subscribed', 'confirmed', 'unsubscribed', 'resubscribed', 'suppressed', 'admin_action'));
    SQL

    execute <<-SQL
      ALTER TABLE newsletter_consent_events
      ADD CONSTRAINT newsletter_consent_events_source_check
      CHECK (source IN ('public_form', 'signup', 'account_settings', 'admin_import', 'admin_manual', 'provider_webhook', 'confirmation_email', 'unsubscribe_link'));
    SQL
  end
end
