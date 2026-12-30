require "rails_helper"

RSpec.shared_examples "a newsletter provider" do
  let(:subscription) { NewsletterSubscription.create!(email: "test@example.com", source: "public_form", status: "subscribed", confirmed_at: Time.current) }
  let(:email) { "test@example.com" }
  let(:payload) { { event_type: "unsubscribed", email: "test@example.com", timestamp: Time.current.iso8601 } }
  let(:signature) { "test-signature" }

  describe "#sync_subscription" do
    it "stores subscription data" do
      provider.sync_subscription(subscription)

      expect(provider.synced?(email)).to be true
      data = provider.synced_subscriptions[email]
      expect(data[:status]).to eq("subscribed")
      expect(data[:source]).to eq("public_form")
    end
  end

  describe "#suppress_contact" do
    it "adds email to suppressed list" do
      provider.sync_subscription(subscription)
      provider.suppress_contact(email)

      expect(provider.suppressed?(email)).to be true
      expect(provider.synced?(email)).to be false
    end
  end

  describe "#process_webhook" do
    it "stores webhook event" do
      provider.process_webhook(payload, signature)

      expect(provider.webhook_events.count).to eq(1)
      event = provider.webhook_events.first
      expect(event[:payload]).to eq(payload)
      expect(event[:signature]).to eq(signature)
    end

    it "returns normalized event data" do
      result = provider.process_webhook(payload, signature)

      expect(result).to include(:event_type, :email, :timestamp)
      expect(result[:event_type]).to eq("unsubscribed")
      expect(result[:email]).to eq("test@example.com")
    end
  end

  describe "#capabilities" do
    it "returns hash with expected keys" do
      caps = provider.capabilities

      expect(caps).to have_key(:supports_webhooks)
      expect(caps).to have_key(:supports_suppression_list)
      expect(caps).to have_key(:supports_tags)
      expect(caps.values).to all(be_in([ true, false ]))
    end
  end
end
