class AddUnsubscribeTokenToNewsletterSubscriptions < ActiveRecord::Migration[8.1]
  def change
    add_column :newsletter_subscriptions, :unsubscribe_token_digest, :string, limit: 64
    add_index :newsletter_subscriptions, :unsubscribe_token_digest
  end
end
