require "rails_helper"

RSpec.describe NewsletterConsentEvent, type: :model do
  let(:subscription) { NewsletterSubscription.create!(email: "test@example.com", source: "public_form") }

  describe "validations" do
    it "is valid with valid attributes" do
      event = described_class.new(
        newsletter_subscription: subscription,
        event_type: "subscribed",
        source: "public_form",
        event_timestamp: Time.current
      )
      expect(event).to be_valid
    end

    it "requires event_type" do
      event = described_class.new(newsletter_subscription: subscription, source: "public_form", event_timestamp: Time.current)
      expect(event).not_to be_valid
      expect(event.errors[:event_type]).to be_present
    end

    it "requires source" do
      event = described_class.new(newsletter_subscription: subscription, event_type: "subscribed", event_timestamp: Time.current)
      expect(event).not_to be_valid
      expect(event.errors[:source]).to be_present
    end

    it "validates event_type inclusion" do
      event = described_class.new(newsletter_subscription: subscription, event_type: "invalid", source: "public_form", event_timestamp: Time.current)
      expect(event).not_to be_valid
      expect(event.errors[:event_type]).to be_present
    end

    it "validates source inclusion" do
      event = described_class.new(newsletter_subscription: subscription, event_type: "subscribed", source: "invalid", event_timestamp: Time.current)
      expect(event).not_to be_valid
      expect(event.errors[:source]).to be_present
    end
  end

  describe "append-only behavior" do
    let!(:event) { described_class.create!(newsletter_subscription: subscription, event_type: "subscribed", source: "public_form", event_timestamp: Time.current) }

    it "prevents updates" do
      expect { event.update!(event_type: "confirmed") }.to raise_error(ActiveRecord::RecordNotSaved)
    end

    it "prevents deletion" do
      expect { event.destroy! }.to raise_error(ActiveRecord::RecordNotDestroyed)
    end
  end

  describe "associations" do
    it "belongs to newsletter_subscription" do
      event = described_class.create!(newsletter_subscription: subscription, event_type: "subscribed", source: "public_form", event_timestamp: Time.current)
      expect(event.newsletter_subscription).to eq(subscription)
    end

    it "belongs to actor (optional)" do
      user = User.create!(email: "actor@example.com", password: "password123", first_name: "Actor", last_name: "User")
      event = described_class.create!(newsletter_subscription: subscription, event_type: "admin_action", source: "admin_manual", event_timestamp: Time.current, actor: user)
      expect(event.actor).to eq(user)
    end
  end
end
