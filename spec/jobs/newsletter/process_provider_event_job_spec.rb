require "rails_helper"

RSpec.describe Newsletter::ProcessProviderEventJob, type: :job do
  let(:subscription) { NewsletterSubscription.create!(email: "test@example.com", source: "public_form", status: "pending") }
  let(:fake_provider) { Newsletter::FakeProvider.new }
  let(:payload) { { event_type: "unsubscribed", email: "test@example.com", timestamp: Time.current.iso8601 } }
  let(:signature) { "test-signature" }

  before do
    allow(Newsletter).to receive(:provider).and_return(fake_provider)
  end

  describe "#perform" do
    it "processes unsubscribe event" do
      subscription.update!(status: "subscribed")

      described_class.perform_now("fake", payload, signature)

      expect(subscription.reload).to be_unsubscribed
    end

    it "processes bounce event" do
      subscription.update!(status: "subscribed")

      bounce_payload = { event_type: "bounced", email: "test@example.com", timestamp: Time.current.iso8601 }
      described_class.perform_now("fake", bounce_payload, signature)

      expect(subscription.reload).to be_suppressed
    end

    it "processes complaint event" do
      subscription.update!(status: "subscribed")

      complaint_payload = { event_type: "complained", email: "test@example.com", timestamp: Time.current.iso8601 }
      described_class.perform_now("fake", complaint_payload, signature)

      expect(subscription.reload).to be_suppressed
    end

    it "processes subscribe event for pending subscription" do
      # Need a valid token for confirm! to work
      raw_token = subscription.generate_confirmation_token!
      confirmed_payload = { event_type: "subscribed", email: "test@example.com", timestamp: Time.current.iso8601, token: raw_token }
      described_class.perform_now("fake", confirmed_payload, signature)

      expect(subscription.reload).to be_subscribed
    end

    it "does not reactivate unsubscribed subscription from provider event" do
      subscription.update!(status: "unsubscribed")

      resub_payload = { event_type: "subscribed", email: "test@example.com", timestamp: Time.current.iso8601 }
      described_class.perform_now("fake", resub_payload, signature)

      expect(subscription.reload).to be_unsubscribed
    end

    it "does not reactivate suppressed subscription from provider event" do
      subscription.update!(status: "suppressed")

      resub_payload = { event_type: "subscribed", email: "test@example.com", timestamp: Time.current.iso8601 }
      described_class.perform_now("fake", resub_payload, signature)

      expect(subscription.reload).to be_suppressed
    end

    it "does nothing if subscription not found" do
      expect {
        described_class.perform_now("fake", { event_type: "unsubscribed", email: "nonexistent@example.com" }, signature)
      }.not_to raise_error
    end

    it "stores webhook event in provider" do
      described_class.perform_now("fake", payload, signature)

      expect(fake_provider.webhook_events.count).to eq(1)
      expect(fake_provider.webhook_events.first[:payload]).to eq(payload)
    end
  end
end
