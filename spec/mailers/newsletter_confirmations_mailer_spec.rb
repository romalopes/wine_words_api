require "rails_helper"

RSpec.describe NewsletterConfirmationsMailer, type: :mailer do
  let(:subscription) { NewsletterSubscription.create!(email: "test@example.com", source: "public_form", status: "pending") }
  let(:raw_token) { subscription.generate_confirmation_token! }
  let(:mail) { NewsletterConfirmationsMailer.confirmation(subscription, raw_token) }
  let(:frontend_url) { ENV["FRONTEND_URL"].presence || "http://localhost:5173" }
  let(:encoded_token) { ERB::Util.url_encode(raw_token) }

  describe "#confirmation" do
    it "renders the headers" do
      expect(mail.subject).to eq("Confirm your Wine Words newsletter subscription")
      expect(mail.to).to eq([ "test@example.com" ])
      expect(mail.from).to eq([ "support@wine-words.com" ])
    end

    it "renders the body with confirmation link" do
      expect(mail.body.encoded).to include("Thanks for subscribing to the Wine Words newsletter!")
      expect(mail.body.encoded).to include("#{frontend_url}/newsletter/confirm?token=#{encoded_token}")
    end

    it "includes an unsubscribe link" do
      # The mailer generates a fresh unsubscribe token, so check for the pattern
      expect(mail.body.encoded).to match(%r{#{Regexp.escape(frontend_url)}\/newsletter\/unsubscribe\?token=[a-zA-Z0-9_-]+})
    end

    it "has both text and HTML parts" do
      expect(mail.parts.map(&:content_type)).to include("text/plain; charset=UTF-8")
      expect(mail.parts.map(&:content_type)).to include("text/html; charset=UTF-8")
    end
  end
end
