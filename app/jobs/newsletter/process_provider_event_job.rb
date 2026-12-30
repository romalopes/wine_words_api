module Newsletter
  class ProcessProviderEventJob < ApplicationJob
    queue_as :default
    retry_on StandardError, wait: :exponentially_longer, attempts: 3

    def perform(provider_name, payload, signature)
      provider = Newsletter.provider
      return unless provider

      # Normalize provider event to internal format
      event = provider.process_webhook(payload, signature)
      return unless event

      # Find subscription by email
      email = Newsletter::EmailNormalizer.normalize(event[:email] || event.dig(:data, :email))
      return unless email.present?

      subscription = NewsletterSubscription.find_by(email: email)
      return unless subscription

      # Map provider event to internal action
      case event[:event_type]&.downcase
      when "unsubscribed", "unsubscribe", "optout"
        subscription.unsubscribe! unless subscription.unsubscribed? || subscription.suppressed?
      when "bounced", "hard_bounce", "soft_bounce"
        subscription.suppress!("bounce") unless subscription.suppressed?
      when "complained", "spam_complaint", "abuse"
        subscription.suppress!("complaint") unless subscription.suppressed?
      when "subscribed", "subscribed_confirmed", "optin"
        subscription.confirm!(event[:token]) if subscription.pending? && event[:token].present?
      end
    rescue StandardError => e
      Rails.logger.error("[Newsletter::ProcessProviderEventJob] Failed: #{e.message}")
      raise # Trigger retry
    end
  end
end
