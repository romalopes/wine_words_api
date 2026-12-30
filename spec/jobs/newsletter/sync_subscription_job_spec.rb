require "rails_helper"

RSpec.describe Newsletter::SyncSubscriptionJob, type: :job do
  let(:subscription) { NewsletterSubscription.create!(email: "test@example.com", source: "public_form", status: "pending") }
  let(:fake_provider) { Newsletter::FakeProvider.new }

  before do
    allow(Newsletter).to receive(:provider).and_return(fake_provider)
  end

  after do
    fake_provider.reset!
  end

  describe "#perform" do
    it "syncs subscribed subscription to provider" do
      subscription.update!(status: "subscribed", confirmed_at: Time.current)

      described_class.perform_now(subscription.id)

      expect(fake_provider.synced?("test@example.com")).to be true
      expect(fake_provider.synced_subscriptions["test@example.com"][:status]).to eq("subscribed")
    end

    it "suppresses unsubscribed subscription" do
      subscription.update!(status: "unsubscribed", unsubscribed_at: Time.current)

      described_class.perform_now(subscription.id)

      expect(fake_provider.suppressed?("test@example.com")).to be true
      expect(fake_provider.synced?("test@example.com")).to be false
    end

    it "suppresses suppressed subscription" do
      subscription.update!(status: "suppressed")

      described_class.perform_now(subscription.id)

      expect(fake_provider.suppressed?("test@example.com")).to be true
    end

    it "does not sync pending subscription" do
      described_class.perform_now(subscription.id)

      expect(fake_provider.synced?("test@example.com")).to be false
      expect(fake_provider.suppressed?("test@example.com")).to be false
    end

    it "does nothing if subscription not found" do
      expect {
        described_class.perform_now(999999)
      }.not_to raise_error
    end

    it "re-reads subscription state before syncing" do
      subscription.update!(status: "subscribed")

      # Change status after job is enqueued but before it runs
      subscription.update!(status: "unsubscribed")

      described_class.perform_now(subscription.id)

      expect(fake_provider.suppressed?("test@example.com")).to be true
      expect(fake_provider.synced?("test@example.com")).to be false
    end
  end
end
