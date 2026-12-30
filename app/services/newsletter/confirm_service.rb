module Newsletter
  class ConfirmService
    Result = Struct.new(:success, :message, :subscription, keyword_init: true)

    def self.call(raw_token)
      new(raw_token).call
    end

    def initialize(raw_token)
      @raw_token = raw_token
    end

    def call
      return failure("Invalid token") if @raw_token.blank?

      digest = Newsletter::TokenGenerator.digest_token(@raw_token)
      subscription = NewsletterSubscription.find_by(confirmation_token_digest: digest)

      return failure("Invalid or expired token") unless subscription
      return failure("Token expired") if subscription.confirmation_expired?
      return failure("Invalid token state") unless subscription.pending?

      if subscription.confirm!(@raw_token)
        # Enqueue provider sync after successful confirmation
        Newsletter::SyncSubscriptionJob.perform_later(subscription.id)
        Result.new(success: true, message: "Subscription confirmed", subscription: subscription)
      else
        failure("Confirmation failed")
      end
    end

    private

    def failure(message)
      Result.new(success: false, message: message, subscription: nil)
    end
  end
end
