class AddAdminActionToNewsletterConsentEventsSource < ActiveRecord::Migration[8.1]
  def change
    # Drop and recreate the source check constraint to include 'admin_action'
    execute <<-SQL
      ALTER TABLE newsletter_consent_events
      DROP CONSTRAINT IF EXISTS newsletter_consent_events_source_check;
    SQL

    execute <<-SQL
      ALTER TABLE newsletter_consent_events
      ADD CONSTRAINT newsletter_consent_events_source_check
      CHECK (source IN ('public_form', 'signup', 'account_settings', 'admin_import', 'admin_manual', 'provider_webhook', 'confirmation_email', 'unsubscribe_link', 'admin_action'));
    SQL
  end
end
