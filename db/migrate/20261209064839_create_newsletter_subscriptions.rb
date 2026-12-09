class CreateNewsletterSubscriptions < ActiveRecord::Migration[8.1]
  def change
    enable_extension 'citext' unless extension_enabled?('citext')

    create_table :newsletter_subscriptions do |t|
      t.references :user, foreign_key: { to_table: :users }, null: true, index: true
      t.citext :email, null: false
      t.string :status, null: false, default: 'pending', limit: 20
      t.string :source, null: false, limit: 30
      t.string :confirmation_token_digest, limit: 64, index: true
      t.timestamptz :confirmation_sent_at
      t.timestamptz :confirmed_at
      t.timestamptz :consented_at
      t.timestamptz :unsubscribed_at
      t.timestamptz :last_subscribed_at
      t.timestamps
    end

    add_index :newsletter_subscriptions, :email, unique: true
    add_index :newsletter_subscriptions, :status, where: "status IN ('subscribed', 'pending')", name: 'index_newsletter_subscriptions_on_eligible_status'

    # Check constraints
    execute <<-SQL
      ALTER TABLE newsletter_subscriptions
      ADD CONSTRAINT newsletter_subscriptions_status_check
      CHECK (status IN ('pending', 'subscribed', 'unsubscribed', 'suppressed'));
    SQL

    execute <<-SQL
      ALTER TABLE newsletter_subscriptions
      ADD CONSTRAINT newsletter_subscriptions_source_check
      CHECK (source IN ('public_form', 'signup', 'account_settings', 'admin_import', 'admin_manual'));
    SQL
  end
end
