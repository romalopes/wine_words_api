module Newsletter
  class ResubscribeService
    Result = Struct.new(:success, :message, :subscription, :confirmation_token, keyword_init: true)

    def self.call(email:, source: "account_settings", request_metadata: {})
      new(email, source, request_metadata).call
    end

    def initialize(email, source, request_metadata)
      @email = Newsletter::EmailNormalizer.normalize(email)
      @source = source
      @request_metadata = request_metadata
    end

    def call
      subscription = NewsletterSubscription.find_by(email: @email)
      return failure("No subscription found") unless subscription

      return failure("Cannot resubscribe from current state") unless subscription.unsubscribed?

      raw_token = subscription.resubscribe!
      subscription.record_consent_event("resubscribed", @source, evidence_metadata: @request_metadata)
      Newsletter::SendConfirmationJob.perform_later(subscription.id, raw_token)

      Result.new(success: true, message: "Confirmation email sent for resubscription", subscription: subscription, confirmation_token: raw_token)
    end

    private

    def failure(message)
      Result.new(success: false, message: message, subscription: nil, confirmation_token: nil)
    end
  end
end
