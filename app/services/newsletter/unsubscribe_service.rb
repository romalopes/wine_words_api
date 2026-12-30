module Newsletter
  class UnsubscribeService
    Result = Struct.new(:success, :message, :subscription, keyword_init: true)

    def self.call(raw_token: nil, user: nil)
      new(raw_token: raw_token, user: user).call
    end

    def initialize(raw_token: nil, user: nil)
      @raw_token = raw_token
      @user = user
    end

    def call
      subscription = find_subscription
      return failure("Subscription not found") unless subscription

      # Check if already unsubscribed or suppressed
      if subscription.unsubscribed? || subscription.suppressed?
        return Result.new(success: true, message: "Already unsubscribed", subscription: subscription)
      end

      # Verify token if provided (for public unsubscribe links)
      if @raw_token.present?
        return failure("Invalid unsubscribe token") unless subscription.unsubscribe!(@raw_token)
      else
        # Authenticated unsubscribe (no token needed)
        return failure("Unable to unsubscribe") unless subscription.unsubscribe!
      end

      # Enqueue provider suppression job
      Newsletter::SyncSubscriptionJob.perform_later(subscription.id)

      Result.new(success: true, message: "Unsubscribed successfully", subscription: subscription)
    end

    private

    def find_subscription
      if @raw_token.present?
        digest = Newsletter::TokenGenerator.digest_token(@raw_token)
        NewsletterSubscription.find_by(unsubscribe_token_digest: digest)
      elsif @user.present?
        # Find by user first, then fall back to email (for anonymous subscriptions
        # created via public form before the user logged in).
        NewsletterSubscription.for_user(@user).first || NewsletterSubscription.for_email(@user.email).first
      end
    end

    def failure(message)
      Result.new(success: false, message: message, subscription: nil)
    end
  end
end
