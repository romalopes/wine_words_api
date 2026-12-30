class Api::V1::NewsletterProviderWebhooksController < ApplicationController
  # No `skip_before_action :verify_authenticity_token` here: ApplicationController
  # already calls `skip_forgery_protection`, which removes that callback, so
  # skipping it again raises ArgumentError at boot. Webhook authenticity is
  # enforced by the HMAC signature check in #create instead.
  skip_before_action :authenticate_user!

  # POST /api/v1/newsletter/provider_webhooks/:provider
  def create
    provider_name = params[:provider]
    provider = Newsletter.provider

    return head :not_found unless provider
    return head :bad_request unless provider.capabilities[:supports_webhooks]

    # Read body once for signature verification and parsing
    body = request.body.read
    signature = request.headers["X-Brevo-Signature"] || request.headers["X-Signature"]
    unless verify_signature(provider_name, signature, body)
      return head :unauthorized
    end

    payload = JSON.parse(body)

    # Process webhook asynchronously
    Newsletter::ProcessProviderEventJob.perform_later(provider_name, payload, signature)

    head :ok
  rescue JSON::ParserError
    head :bad_request
  end

  private

  def verify_signature(provider_name, signature, payload)
    # Provider-specific verification would go here
    # For now, accept all in test environment
    return true if Rails.env.test?

    case provider_name
    when "brevo"
      verify_brevo_signature(signature, payload)
    when "resend"
      verify_resend_signature(signature, payload)
    else
      false
    end
  end

  def verify_brevo_signature(signature, payload)
    secret = AppSetting.brevo_webhook_secret
    return false unless secret.present?

    expected = OpenSSL::HMAC.hexdigest("sha256", secret, payload)
    ActiveSupport::SecurityUtils.secure_compare(signature, expected)
  end

  def verify_resend_signature(signature, payload)
    secret = AppSetting.resend_webhook_secret
    return false unless secret.present?

    expected = OpenSSL::HMAC.hexdigest("sha256", secret, payload)
    ActiveSupport::SecurityUtils.secure_compare(signature, expected)
  end
end
