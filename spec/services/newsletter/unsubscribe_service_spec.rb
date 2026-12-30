require "rails_helper"

RSpec.describe Newsletter::UnsubscribeService do
  describe ".call" do
    let(:subscription) { NewsletterSubscription.create!(email: "unsub@example.com", source: "public_form", status: "subscribed") }
    let(:raw_token) { subscription.generate_unsubscribe_token! }

    it "unsubscribes with valid token" do
      result = described_class.call(raw_token: raw_token)

      expect(result.success).to be true
      expect(result.subscription).to be_unsubscribed
      expect(result.subscription.unsubscribed_at).to be_present
    end

    it "rejects invalid token with generic message (security: no enumeration)" do
      result = described_class.call(raw_token: "invalid_token")

      expect(result.success).to be false
      expect(result.message).to eq("Subscription not found")
    end

    it "unsubscribes authenticated user without token" do
      user = User.create!(email: "user@example.com", password: "password123", first_name: "Test", last_name: "User")
      sub = NewsletterSubscription.create!(email: "user@example.com", source: "account_settings", status: "subscribed", user: user)

      result = described_class.call(user: user)

      expect(result.success).to be true
      expect(result.subscription).to be_unsubscribed
    end

    it "returns success for already unsubscribed" do
      subscription.update!(status: "unsubscribed")

      result = described_class.call(raw_token: raw_token)

      expect(result.success).to be true
    end

    it "returns success for suppressed" do
      subscription.update!(status: "suppressed")

      result = described_class.call(raw_token: raw_token)

      expect(result.success).to be true
    end

    it "returns failure when subscription not found" do
      result = described_class.call(raw_token: "nonexistent_token")

      expect(result.success).to be false
      expect(result.message).to eq("Subscription not found")
    end
  end
end
