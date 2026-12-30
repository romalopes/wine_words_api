class NewsletterConfirmationsMailer < ApplicationMailer
  def confirmation(subscription, raw_token)
    @subscription = subscription
    @raw_token = raw_token
    @confirmation_url = "#{frontend_url}/newsletter/confirm?token=#{ERB::Util.url_encode(raw_token)}"
    @unsubscribe_url = "#{frontend_url}/newsletter/unsubscribe?token=#{ERB::Util.url_encode(subscription.generate_unsubscribe_token!)}"

    mail(
      to: subscription.email,
      subject: "Confirm your Wine Words newsletter subscription"
    )
  end

  private

  # Base URL of the React SPA. Confirmation/unsubscribe links land on the
  # frontend `/newsletter/confirm` and `/newsletter/unsubscribe` routes, which
  # render a UI and call the confirmation API behind the scenes — instead of
  # dumping raw API JSON in the subscriber's browser.
  # Overridden per deploy with FRONTEND_URL (defaults to the local Vite dev
  # server, matching EmailVerification.frontend_url).
  def frontend_url
    ENV["FRONTEND_URL"].presence || "http://localhost:5173"
  end
end
