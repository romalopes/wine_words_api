class Api::V1::NewsletterSubscriptionsController < ApplicationController
  include TurnstileVerifiable

  skip_before_action :authenticate_user!, only: [ :create ]

  # POST /api/v1/newsletter/subscriptions
  def create
    # Verify Turnstile before processing
    turnstile_token = params[:turnstile_token]
    return unless verify_turnstile!(action: "newsletter_signup", token: turnstile_token)

    email = params[:email]
    return render json: generic_response, status: :unprocessable_entity if email.blank?

    result = Newsletter::SubscribeService.call(
      email: email,
      source: "public_form",
      request_metadata: {
        ip: request.remote_ip,
        user_agent: request.user_agent
      }
    )

    render json: generic_response, status: :ok
  end

  private

  def generic_response
    {
      status: "success",
      message: "If the email address exists, a confirmation email has been sent."
    }
  end
end
