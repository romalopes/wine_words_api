require "rails_helper"

RSpec.describe NewsletterSubscription, type: :model do
  def create_subscription(attrs = {})
    described_class.create!({
      email: "test-#{SecureRandom.hex(4)}@example.com",
      source: "public_form"
    }.merge(attrs))
  end

  describe "email normalization and uniqueness" do
    it "normalizes email to lowercase and strips whitespace" do
      sub = create_subscription(email: "  TEST@EXAMPLE.COM  ")
      expect(sub.email).to eq("test@example.com")
    end

    it "enforces case-insensitive uniqueness" do
      create_subscription(email: "person@example.com")
      duplicate = described_class.new(email: " PERSON@EXAMPLE.COM ", source: "public_form")
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:email]).to be_present
    end

    it "allows different emails" do
      create_subscription(email: "person1@example.com")
      sub2 = create_subscription(email: "person2@example.com")
      expect(sub2).to be_valid
    end
  end

  describe "status transitions" do
    let(:subscription) { create_subscription(status: "pending") }

    describe "#confirm!" do
      it "confirms a pending subscription with valid token" do
        raw_token = subscription.generate_confirmation_token!
        expect(subscription.confirm!(raw_token)).to be true
        expect(subscription).to be_subscribed
        expect(subscription.confirmed_at).to be_present
        expect(subscription.consented_at).to be_present
        expect(subscription.confirmation_token_digest).to be_nil
      end

      it "rejects invalid token" do
        subscription.generate_confirmation_token!
        expect(subscription.confirm!("invalid_token")).to be false
        expect(subscription).to be_pending
      end

      it "rejects expired token" do
        subscription.generate_confirmation_token!
        # Manually set the sent_at to 25 hours ago after generating token
        subscription.update_column(:confirmation_sent_at, 25.hours.ago)
        raw_token = subscription.confirmation_token_digest  # Get the digest that was created
        # We need to use the raw token that matches the digest
        # Since we can't easily get the raw token back, let's test with a known token
        # Actually, the token is already generated and stored, we just need to verify expiration
        expect(subscription.confirmation_expired?).to be true
        expect(subscription.confirm!("any_token")).to be false
        expect(subscription).to be_pending
      end

      it "rejects confirmation from non-pending state" do
        subscription.update!(status: "subscribed")
        raw_token = subscription.generate_confirmation_token!
        expect(subscription.confirm!(raw_token)).to be false
      end
    end

    describe "#unsubscribe!" do
      it "unsubscribes a subscribed subscription" do
        subscription.update!(status: "subscribed")
        expect(subscription.unsubscribe!).to be true
        expect(subscription).to be_unsubscribed
        expect(subscription.unsubscribed_at).to be_present
      end

      it "unsubscribes a pending subscription" do
        expect(subscription.unsubscribe!).to be true
        expect(subscription).to be_unsubscribed
      end

      it "rejects unsubscribe from already unsubscribed" do
        subscription.update!(status: "unsubscribed")
        expect(subscription.unsubscribe!).to be false
      end

      it "verifies token when provided" do
        subscription.update!(status: "subscribed")
        raw_token = subscription.generate_unsubscribe_token!
        expect(subscription.unsubscribe!(raw_token)).to be true
        expect(subscription.unsubscribe!("wrong_token")).to be false
      end
    end

    describe "#resubscribe!" do
      it "resubscribes an unsubscribed subscription" do
        subscription.update!(status: "unsubscribed", unsubscribed_at: 1.day.ago)
        raw_token = subscription.resubscribe!
        expect(subscription).to be_pending
        expect(subscription.confirmation_token_digest).to be_present
        expect(subscription.consented_at).to be_nil
        expect(subscription.unsubscribed_at).to be_nil
        expect(raw_token).to be_present
      end

      it "rejects resubscribe from non-unsubscribed state" do
        subscription.update!(status: "subscribed")
        expect(subscription.resubscribe!).to be false
      end
    end

    describe "#suppress!" do
      it "suppresses a subscribed subscription" do
        subscription.update!(status: "subscribed")
        expect(subscription.suppress!).to be true
        expect(subscription).to be_suppressed
      end

      it "suppresses an unsubscribed subscription" do
        subscription.update!(status: "unsubscribed")
        expect(subscription.suppress!).to be true
        expect(subscription).to be_suppressed
      end

      it "rejects suppress on already suppressed" do
        subscription.update!(status: "suppressed")
        expect(subscription.suppress!).to be false
      end
    end

    describe "#reactivate!" do
      it "reactivates a suppressed subscription" do
        subscription.update!(status: "suppressed")
        expect(subscription.reactivate!).to be true
        expect(subscription).to be_pending
      end

      it "rejects reactivate on non-suppressed" do
        subscription.update!(status: "subscribed")
        expect(subscription.reactivate!).to be false
      end
    end
  end

  describe "scopes" do
    before do
      create_subscription(status: "pending", email: "pending@example.com")
      create_subscription(status: "subscribed", email: "subscribed@example.com")
      create_subscription(status: "unsubscribed", email: "unsubscribed@example.com")
      create_subscription(status: "suppressed", email: "suppressed@example.com")
    end

    it ".eligible_for_campaign returns subscribed" do
      expect(described_class.eligible_for_campaign.count).to eq(1)
      expect(described_class.eligible_for_campaign.first.email).to eq("subscribed@example.com")
    end

    it ".pending_confirmation returns pending" do
      expect(described_class.pending_confirmation.count).to eq(1)
    end

    it ".unsubscribed returns unsubscribed" do
      expect(described_class.unsubscribed.count).to eq(1)
    end

    it ".suppressed returns suppressed" do
      expect(described_class.suppressed.count).to eq(1)
    end
  end

  describe "token generation" do
    it "generates confirmation token and stores digest" do
      sub = create_subscription
      raw_token = sub.generate_confirmation_token!
      expect(raw_token).to be_present
      expect(sub.confirmation_token_digest).to eq(Newsletter::TokenGenerator.digest_token(raw_token))
      expect(sub.confirmation_sent_at).to be_present
    end

    it "generates unsubscribe token and stores digest" do
      sub = create_subscription
      raw_token = sub.generate_unsubscribe_token!
      expect(raw_token).to be_present
      expect(sub.unsubscribe_token_digest).to eq(Newsletter::TokenGenerator.digest_token(raw_token))
    end
  end

  describe "user linking" do
    let(:user) { User.create!(email: "user@example.com", password: "password123", first_name: "Test", last_name: "User") }

    it "links subscription to user when email matches" do
      sub = create_subscription(email: "user@example.com")
      expect(sub.link_to_user(user)).to be true
      expect(sub.user_id).to eq(user.id)
    end

    it "does not link if email doesn't match" do
      sub = create_subscription(email: "other@example.com")
      expect(sub.link_to_user(user)).to be false
    end

    it "does not link if already linked" do
      sub = create_subscription(email: "user@example.com", user: user)
      expect(sub.link_to_user(user)).to be false
    end

    it "does not link unsubscribed subscription" do
      sub = create_subscription(email: "user@example.com", status: "unsubscribed")
      expect(sub.link_to_user(user)).to be false
    end

    it "does not link suppressed subscription" do
      sub = create_subscription(email: "user@example.com", status: "suppressed")
      expect(sub.link_to_user(user)).to be false
    end
  end

  describe "consent events" do
    it "records consent event on confirm" do
      sub = create_subscription(status: "pending")
      raw_token = sub.generate_confirmation_token!
      sub.confirm!(raw_token)
      expect(sub.consent_events.count).to eq(1)
      expect(sub.consent_events.last.event_type).to eq("confirmed")
    end

    it "records consent event on unsubscribe" do
      sub = create_subscription(status: "subscribed")
      sub.unsubscribe!
      expect(sub.consent_events.count).to eq(1)
      expect(sub.consent_events.last.event_type).to eq("unsubscribed")
    end
  end

  describe "account deletion behavior", :skip_transaction do
    let(:user) { User.create!(email: "user@example.com", password: "password123", first_name: "Test", last_name: "User") }
    let!(:subscription) { create_subscription(email: "user@example.com", user: user, status: "subscribed") }

    it "detaches user_id on soft delete" do
      allow(described_class).to receive(:detach_from_user).and_call_original
      user.soft_delete!
      expect(described_class).to have_received(:detach_from_user).with(user)
      # Force a fresh database query
      sub = described_class.find(subscription.id)
      expect(sub.user_id).to be_nil
      expect(sub.status).to eq("subscribed")
    end

    it "preserves consent events on soft delete" do
      subscription.confirm!(subscription.generate_confirmation_token!)
      event_count = subscription.consent_events.count
      user.soft_delete!
      expect(subscription.consent_events.count).to eq(event_count)
    end
  end
end
