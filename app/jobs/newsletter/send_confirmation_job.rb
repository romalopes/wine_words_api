module Newsletter
  class SendConfirmationJob < ApplicationJob
    queue_as :default

    def perform(subscription_id, raw_token)
      NewsletterSubscription.uncached do
        subscription = NewsletterSubscription.find_by(id: subscription_id)
        return unless subscription&.pending?
        return if subscription.confirmation_expired?

        NewsletterConfirmationsMailer.confirmation(subscription, raw_token).deliver_later
      end
    end
  end
end
