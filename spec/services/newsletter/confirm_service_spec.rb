require "rails_helper"

RSpec.describe Newsletter::ConfirmService do
  describe ".call" do
    let(:subscription) { NewsletterSubscription.create!(email: "confirm@example.com", source: "public_form", status: "pending") }
    let(:raw_token) { subscription.generate_confirmation_token! }

    it "confirms a pending subscription with valid token" do
      result = described_class.call(raw_token)

      expect(result.success).to be true
      expect(result.subscription).to be_subscribed
      expect(result.subscription.confirmed_at).to be_present
    end

    it "rejects invalid token" do
      result = described_class.call("invalid_token")

      expect(result.success).to be false
      expect(result.message).to eq("Invalid or expired token")
    end

    it "rejects expired token" do
      # Create a subscription, generate token, then manually set old confirmation_sent_at
      old_subscription = NewsletterSubscription.create!(
        email: "expired-#{SecureRandom.hex(4)}@example.com",
        source: "public_form",
        status: "pending"
      )
      raw_token = old_subscription.generate_confirmation_token!
      # Overwrite confirmation_sent_at to be 25 hours ago (bypassing generate_confirmation_token!'s update)
      old_subscription.update_column(:confirmation_sent_at, 25.hours.ago)

      result = described_class.call(raw_token)

      expect(result.success).to be false
      expect(result.message).to eq("Token expired")
    end

    it "rejects confirmation for non-pending subscription" do
      subscription.update!(status: "subscribed")

      result = described_class.call(raw_token)

      expect(result.success).to be false
    end

    it "rejects blank token" do
      result = described_class.call("")
      expect(result.success).to be false

      result = described_class.call(nil)
      expect(result.success).to be false
    end
  end
end
