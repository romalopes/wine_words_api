module Newsletter
  # Fake provider for testing - stores state in memory
  class FakeProvider < Provider
    attr_reader :synced_subscriptions, :suppressed_contacts, :webhook_events

    def initialize
      @synced_subscriptions = {}
      @suppressed_contacts = Set.new
      @webhook_events = []
    end

    def sync_subscription(subscription)
      @synced_subscriptions[subscription.email] = {
        status: subscription.status,
        source: subscription.source,
        confirmed_at: subscription.confirmed_at,
        consented_at: subscription.consented_at,
        synced_at: Time.current
      }
    end

    def suppress_contact(email)
      @suppressed_contacts.add(email.downcase)
      @synced_subscriptions.delete(email.downcase)
    end

    def process_webhook(payload, signature)
      @webhook_events << { payload: payload, signature: signature, received_at: Time.current }
      # Normalize to internal event format - handle both string and symbol keys
      normalized_payload = payload.with_indifferent_access
      {
        event_type: normalized_payload[:event_type],
        email: normalized_payload[:email],
        timestamp: normalized_payload[:timestamp] || Time.current,
        token: normalized_payload[:token],
        provider_data: payload
      }
    end

    def capabilities
      {
        supports_webhooks: true,
        supports_suppression_list: true,
        supports_tags: false
      }
    end

    def reset!
      @synced_subscriptions.clear
      @suppressed_contacts.clear
      @webhook_events.clear
    end

    def synced?(email)
      @synced_subscriptions.key?(email.downcase)
    end

    def suppressed?(email)
      @suppressed_contacts.include?(email.downcase)
    end
  end
end
