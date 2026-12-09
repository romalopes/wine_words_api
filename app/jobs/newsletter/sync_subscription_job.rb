module Newsletter
  class SyncSubscriptionJob < ApplicationJob
    queue_as :default
    retry_on StandardError, wait: :exponentially_longer, attempts: 5

    def perform(subscription_id)
      subscription = NewsletterSubscription.find_by(id: subscription_id)
      return unless subscription

      # Re-read current state before syncing
      subscription.reload
      return unless subscription.eligible_for_campaign? || subscription.unsubscribed? || subscription.suppressed?

      provider = Newsletter.provider
      return unless provider

      if subscription.eligible_for_campaign?
        provider.sync_subscription(subscription)
      else
        provider.suppress_contact(subscription.email)
      end
    rescue StandardError => e
      Rails.logger.error("[Newsletter::SyncSubscriptionJob] Failed for subscription #{subscription_id}: #{e.message}")
      raise # Trigger retry
    end
  end
end