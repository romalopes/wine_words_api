module Newsletter
  class SubscribeService
    Result = Struct.new(:status, :message, :subscription, keyword_init: true)

    def self.call(email:, source: "public_form", request_metadata: {})
      new(email, source, request_metadata).call
    end

    def initialize(email, source, request_metadata)
      @email = Newsletter::EmailNormalizer.normalize(email)
      @source = source
      @request_metadata = request_metadata
    end

    def call
      subscription, created = find_or_create_subscription

      if created
        # New subscription
        send_confirmation(subscription)
        Result.new(status: "pending", message: "Confirmation email sent", subscription: subscription)
      else
        case subscription.status
        when "subscribed"
          Result.new(status: "already_subscribed", message: "Already subscribed", subscription: subscription)
        when "pending"
          resend_confirmation(subscription)
          Result.new(status: "confirmation_resent", message: "Confirmation email resent", subscription: subscription)
        when "unsubscribed", "suppressed"
          # Do not silently resubscribe - require explicit opt-in
          Result.new(status: "requires_explicit_opt_in", message: "Please use the signup form to resubscribe", subscription: subscription)
        end
      end
    end

    private

    def find_or_create_subscription
      sub = NewsletterSubscription.find_or_initialize_by(email: @email) do |s|
        s.source = @source
        s.status = "pending"
        s.consented_at = nil
      end
      created = sub.new_record?
      sub.save! if created
      [ sub, created ]
    end

    def send_confirmation(subscription)
      raw_token = subscription.generate_confirmation_token!
      subscription.record_consent_event("subscribed", @source, evidence_metadata: @request_metadata)
      Newsletter::SendConfirmationJob.perform_later(subscription.id, raw_token)
    end

    def resend_confirmation(subscription)
      # Only resend if not recently sent (cooldown)
      return if subscription.confirmation_sent_at.present? && subscription.confirmation_sent_at > 1.minute.ago

      raw_token = subscription.generate_confirmation_token!
      Newsletter::SendConfirmationJob.perform_later(subscription.id, raw_token)
    end
  end
end
