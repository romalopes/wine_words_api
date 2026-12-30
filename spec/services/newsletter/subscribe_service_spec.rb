require "rails_helper"

RSpec.describe Newsletter::SubscribeService do
  describe ".call" do
    it "creates a new pending subscription for a new email" do
      result = described_class.call(email: "new@example.com")

      expect(result.status).to eq('pending')
      expect(result.subscription).to be_pending
      expect(result.subscription.email).to eq("new@example.com")
      expect(result.subscription.source).to eq("public_form")
    end

    it "normalizes email" do
      result = described_class.call(email: "  NEW@EXAMPLE.COM  ")

      expect(result.subscription.email).to eq("new@example.com")
    end

    it "returns already_subscribed for existing subscribed subscription" do
      sub = NewsletterSubscription.create!(email: "existing@example.com", source: "public_form", status: "subscribed")

      result = described_class.call(email: "existing@example.com")

      expect(result.status).to eq('already_subscribed')
      expect(result.subscription).to eq(sub)
    end

    it "resends confirmation for existing pending subscription" do
      sub = NewsletterSubscription.create!(email: "pending@example.com", source: "public_form", status: "pending")

      result = described_class.call(email: "pending@example.com")

      expect(result.status).to eq('confirmation_resent')
      expect(result.subscription).to eq(sub)
    end

    it "requires explicit opt-in for unsubscribed email" do
      sub = NewsletterSubscription.create!(email: "unsub@example.com", source: "public_form", status: "unsubscribed")

      result = described_class.call(email: "unsub@example.com")

      expect(result.status).to eq('requires_explicit_opt_in')
    end

    it "requires explicit opt-in for suppressed email" do
      sub = NewsletterSubscription.create!(email: "suppressed@example.com", source: "public_form", status: "suppressed")

      result = described_class.call(email: "suppressed@example.com")

      expect(result.status).to eq('requires_explicit_opt_in')
    end

    it "records consent event with metadata" do
      result = described_class.call(
        email: "meta@example.com",
        request_metadata: { ip: "1.2.3.4", user_agent: "TestAgent" }
      )

      event = result.subscription.consent_events.last
      expect(event.event_type).to eq("subscribed")
      expect(event.source).to eq("public_form")
      expect(event.evidence_metadata["ip"]).to eq("1.2.3.4")
    end
  end
end
