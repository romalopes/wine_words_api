require "rails_helper"
require_relative "../../shared_examples/newsletter_provider"

RSpec.describe Newsletter::FakeProvider do
  let(:provider) { described_class.new }

  it_behaves_like "a newsletter provider"

  describe "#reset!" do
    it "clears all state" do
      provider.sync_subscription(NewsletterSubscription.create!(email: "test@example.com", source: "public_form", status: "subscribed"))
      provider.suppress_contact("test@example.com")
      provider.process_webhook({ event_type: "unsubscribed" }, "sig")

      provider.reset!

      expect(provider.synced?("test@example.com")).to be false
      expect(provider.suppressed?("test@example.com")).to be false
      expect(provider.webhook_events).to be_empty
    end
  end

  describe "#synced?" do
    it "returns false for unknown email" do
      expect(provider.synced?("unknown@example.com")).to be false
    end

    it "returns true for synced email" do
      sub = NewsletterSubscription.create!(email: "test@example.com", source: "public_form", status: "subscribed")
      provider.sync_subscription(sub)
      expect(provider.synced?("test@example.com")).to be true
    end
  end

  describe "#suppressed?" do
    it "returns false for unknown email" do
      expect(provider.suppressed?("unknown@example.com")).to be false
    end

    it "returns true for suppressed email" do
      provider.suppress_contact("test@example.com")
      expect(provider.suppressed?("test@example.com")).to be true
    end
  end

  describe "case insensitivity" do
    it "treats emails case-insensitively for sync" do
      sub = NewsletterSubscription.create!(email: "Test@Example.com", source: "public_form", status: "subscribed")
      provider.sync_subscription(sub)
      expect(provider.synced?("test@example.com")).to be true
    end

    it "treats emails case-insensitively for suppress" do
      provider.suppress_contact("Test@Example.com")
      expect(provider.suppressed?("test@example.com")).to be true
    end
  end
end
