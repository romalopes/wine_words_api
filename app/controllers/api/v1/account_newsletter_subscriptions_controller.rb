class Api::V1::AccountNewsletterSubscriptionsController < ApplicationController
  before_action :authenticate_user!

  # GET /api/v1/account/newsletter_subscription
  def show
    subscription = NewsletterSubscription.for_user(current_user).first

    if subscription
      render json: subscription_json(subscription)
    else
      # Check if there's a subscription with the same email (anonymous)
      subscription = NewsletterSubscription.for_email(current_user.email).first
      if subscription
        render json: subscription_json(subscription)
      else
        render json: { status: "none", message: "No newsletter subscription found" }
      end
    end
  end

  # POST /api/v1/account/newsletter_subscription
  # Explicit subscribe/resubscribe for authenticated user
  def create
    subscription = NewsletterSubscription.for_user(current_user).first

    if subscription.nil?
      # Check for anonymous subscription with same email
      subscription = NewsletterSubscription.for_email(current_user.email).first
    end

    if subscription
      case subscription.status
      when "subscribed"
        render json: subscription_json(subscription)
      when "pending"
        # Resend confirmation
        raw_token = subscription.generate_confirmation_token!
        Newsletter::SendConfirmationJob.perform_later(subscription.id, raw_token)
        render json: subscription_json(subscription.merge(message: "Confirmation email resent"))
      when "unsubscribed"
        # Resubscribe with new confirmation flow
        result = Newsletter::ResubscribeService.call(
          email: current_user.email,
          source: "account_settings",
          request_metadata: { ip: request.remote_ip, user_agent: request.user_agent }
        )
        if result.success
          subscription = result.subscription
          render json: subscription_json(subscription), status: :ok
        else
          render json: { status: "error", message: result.message }, status: :unprocessable_entity
        end
      when "suppressed"
        render json: { status: "error", message: "This email is suppressed and cannot be subscribed" }, status: :unprocessable_entity
      end
    else
      # Create new subscription for authenticated user
      subscription = NewsletterSubscription.create!(
        email: current_user.email,
        user: current_user,
        source: "account_settings",
        status: "pending"
      )
      subscription.record_consent_event("subscribed", "account_settings", evidence_metadata: { ip: request.remote_ip, user_agent: request.user_agent })

      raw_token = subscription.generate_confirmation_token!
      Newsletter::SendConfirmationJob.perform_later(subscription.id, raw_token)

      render json: subscription_json(subscription), status: :created
    end
  end

  private

  def subscription_json(subscription)
    {
      status: subscription.status,
      email: subscription.email,
      source: subscription.source,
      confirmed_at: subscription.confirmed_at,
      consented_at: subscription.consented_at,
      unsubscribed_at: subscription.unsubscribed_at,
      created_at: subscription.created_at
    }.compact
  end
end
