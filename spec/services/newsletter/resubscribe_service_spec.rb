require "rails_helper"

RSpec.describe Newsletter::ResubscribeService do
  describe ".call" do
    let(:email) { "resub@example.com" }

    it "resubscribes an unsubscribed subscription" do
      sub = NewsletterSubscription.create!(email: email, source: "public_form", status: "unsubscribed", unsubscribed_at: 1.day.ago)

      result = described_class.call(email: email, source: "account_settings")

      expect(result.success).to be true
      expect(result.subscription).to be_pending
      expect(result.subscription.confirmation_token_digest).to be_present
      expect(result.confirmation_token).to be_present
    end

    it "records resubscribed consent event" do
      sub = NewsletterSubscription.create!(email: email, source: "public_form", status: "unsubscribed", unsubscribed_at: 1.day.ago)

      result = described_class.call(email: email, source: "account_settings")

      event = result.subscription.consent_events.last
      expect(event.event_type).to eq("resubscribed")
      expect(event.source).to eq("account_settings")
    end

    it "fails for non-existent subscription" do
      result = described_class.call(email: "nonexistent@example.com")

      expect(result.success).to be false
      expect(result.message).to eq("No subscription found")
    end

    it "fails for non-unsubscribed subscription" do
      NewsletterSubscription.create!(email: email, source: "public_form", status: "subscribed")

      result = described_class.call(email: email)

      expect(result.success).to be false
      expect(result.message).to eq("Cannot resubscribe from current state")
    end

    it "fails for pending subscription" do
      NewsletterSubscription.create!(email: email, source: "public_form", status: "pending")

      result = described_class.call(email: email)

      expect(result.success).to be false
    end

    it "fails for suppressed subscription" do
      NewsletterSubscription.create!(email: email, source: "public_form", status: "suppressed")

      result = described_class.call(email: email)

      expect(result.success).to be false
    end
  end
end
