class NewsletterConfirmationsMailer < ApplicationMailer
  def confirmation(subscription, raw_token)
    @subscription = subscription
    @raw_token = raw_token
    @confirmation_url = newsletter_confirmation_url(token: raw_token)
    @unsubscribe_url = newsletter_unsubscribe_url(token: subscription.generate_unsubscribe_token!)

    mail(
      to: subscription.email,
      subject: 'Confirm your Wine Words newsletter subscription'
    )
  end
end