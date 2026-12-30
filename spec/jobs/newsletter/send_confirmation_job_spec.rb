require "rails_helper"

RSpec.describe Newsletter::SendConfirmationJob, type: :job do
  describe "#perform" do
    it "enqueues confirmation email for pending subscription" do
      subscription = NewsletterSubscription.create!(email: "test-#{SecureRandom.hex(4)}@example.com", source: "public_form", status: "pending")
      raw_token = subscription.generate_confirmation_token!

      expect {
        described_class.perform_now(subscription.id, raw_token)
      }.to have_enqueued_job(ActionMailer::MailDeliveryJob)
    end

    it "does not enqueue for non-pending subscription" do
      subscription = NewsletterSubscription.create!(email: "test-#{SecureRandom.hex(4)}@example.com", source: "public_form", status: "subscribed")
      raw_token = subscription.generate_confirmation_token!

      expect {
        described_class.perform_now(subscription.id, raw_token)
      }.not_to have_enqueued_job(ActionMailer::MailDeliveryJob)
    end

    it "does not enqueue for expired token" do
      # Create subscription, generate token, then manually set old confirmation_sent_at
      subscription = NewsletterSubscription.create!(
        email: "test-#{SecureRandom.hex(4)}@example.com",
        source: "public_form",
        status: "pending"
      )
      raw_token = subscription.generate_confirmation_token!
      # Overwrite confirmation_sent_at to be 25 hours ago (bypassing generate_confirmation_token!'s update)
      subscription.update_column(:confirmation_sent_at, 25.hours.ago)

      expect(subscription.confirmation_expired?).to be true

      expect {
        described_class.perform_now(subscription.id, raw_token)
      }.not_to have_enqueued_job(ActionMailer::MailDeliveryJob)
    end

    it "does nothing if subscription not found" do
      subscription = NewsletterSubscription.create!(email: "test-#{SecureRandom.hex(4)}@example.com", source: "public_form", status: "pending")
      raw_token = subscription.generate_confirmation_token!

      expect {
        described_class.perform_now(999999, raw_token)
      }.not_to have_enqueued_job(ActionMailer::MailDeliveryJob)
    end
  end
end
