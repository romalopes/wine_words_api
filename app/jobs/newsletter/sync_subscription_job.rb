module Newsletter
  class SyncSubscriptionJob < ApplicationJob
    queue_as :default
    retry_on StandardError, wait: :exponentially_longer, attempts: 5

    def perform(subscription_id)
      subscription = NewsletterSubscription.find_by(id: subscription_id)
      return unless subscription

      # Mark as pending sync
      subscription.update!(sync_status: "pending")

      # Re-read current state before syncing
      subscription.reload
      return unless subscription.eligible_for_campaign? || subscription.unsubscribed? || subscription.suppressed?

      provider = Newsletter.provider
      return unless provider

      begin
        if subscription.eligible_for_campaign?
          provider.sync_subscription(subscription)
        else
          provider.suppress_contact(subscription.email)
        end

        # Mark as successfully synced
        subscription.update!(
          sync_status: "synced",
          last_synced_at: Time.current
        )
      rescue StandardError => e
        # Mark as failed
        subscription.update!(sync_status: "failed")
        Rails.logger.error("[Newsletter::SyncSubscriptionJob] Failed for subscription #{subscription_id}: #{e.message}")
        raise # Trigger retry
      end
    end
  end
end
