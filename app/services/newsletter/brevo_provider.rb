module Newsletter
  # Brevo (formerly Sendinblue) provider adapter for newsletter management.
  # Implements the Newsletter::Provider contract.
  class BrevoProvider < Provider
    require "brevo"

    attr_reader :api_key, :list_id, :sender_email, :sender_name

    def initialize(api_key: nil, list_id: nil, sender_email: nil, sender_name: nil)
      @api_key = api_key || AppSetting.brevo_api_key || ENV["BREVO_API_KEY"]
      @list_id = (list_id || AppSetting.brevo_list_id || ENV["BREVO_NEWSLETTER_LIST_ID"])&.to_i
      @sender_email = sender_email || AppSetting.brevo_sender_email || ENV["BREVO_SENDER_EMAIL"]
      @sender_name = sender_name || AppSetting.brevo_sender_name || ENV["BREVO_SENDER_NAME"]

      raise ArgumentError, "Brevo API key not configured" if @api_key.blank?
      raise ArgumentError, "Brevo list ID not configured" if @list_id.blank?

      @client = Brevo::Client.new(api_key: @api_key)
    end

    # Sync a subscription with Brevo.
    # For subscribed: create/update contact, add to list, set attributes.
    # For unsubscribed/suppressed: add to blocklist or update contact.
    def sync_subscription(subscription)
      return unless subscription.eligible_for_campaign? || subscription.unsubscribed? || subscription.suppressed?

      contact_attributes = build_contact_attributes(subscription)

      if subscription.eligible_for_campaign?
        upsert_contact(subscription.email, contact_attributes)
        add_to_list(subscription.email)
      else
        # For unsubscribed/suppressed, add to blocklist
        block_contact(subscription.email)
      end
    rescue Brevo::Error => e
      Rails.logger.error("[Newsletter::BrevoProvider] Sync failed for #{subscription.email}: #{e.message}")
      raise
    end

    # Suppress a contact (unsubscribe/bounce/complaint)
    def suppress_contact(email)
      block_contact(email)
    rescue Brevo::Error => e
      Rails.logger.error("[Newsletter::BrevoProvider] Suppress failed for #{email}: #{e.message}")
      raise
    end

    # Process a webhook event from Brevo
    def process_webhook(payload, signature)
      verify_signature!(payload, signature)

      event_type = payload["event"]
      email = payload["email"]&.downcase
      return { event_type: nil, email: nil } unless email.present?

      case event_type
      when "bounce", "hard_bounce", "soft_bounce"
        { event_type: "bounced", email: email, timestamp: payload["date"] }
      when "complaint", "spam_complaint"
        { event_type: "complained", email: email, timestamp: payload["date"] }
      when "unsubscribed", "unsubscribe"
        { event_type: "unsubscribed", email: email, timestamp: payload["date"] }
      when "subscribed", "optin"
        { event_type: "subscribed", email: email, timestamp: payload["date"] }
      when "open", "click"
        # Analytics events - could be logged but don't change subscription state
        { event_type: event_type, email: email, timestamp: payload["date"] }
      else
        { event_type: "unknown", email: email, timestamp: payload["date"] }
      end
    end

    # Provider capabilities
    def capabilities
      {
        supports_webhooks: true,
        supports_suppression_list: true,
        supports_lists: true,
        supports_tags: true
      }
    end

    private

    def build_contact_attributes(subscription)
      {
        SOURCE: subscription.source,
        CONSENT_DATE: subscription.consented_at&.iso8601,
        CONFIRMED_AT: subscription.confirmed_at&.iso8601,
        UNSUBSCRIBED_AT: subscription.unsubscribed_at&.iso8601,
        LAST_SUBSCRIBED_AT: subscription.last_subscribed_at&.iso8601,
        UPDATED_AT: subscription.updated_at.iso8601
      }.compact
    end

    def upsert_contact(email, attributes)
      @client.contacts.create_or_update_contact(
        email: email,
        attributes: attributes,
        update_enabled: true
      )
    end

    def add_to_list(email)
      return unless list_id.present?

      @client.lists.add_contact_to_list(
        list_id: list_id,
        contact: { email: email }
      )
    end

    def block_contact(email)
      # Add to blocklist (unsubscribe)
      @client.contacts.add_contact_to_blocklist(email: email)
    end

    def verify_signature!(payload, signature)
      secret = AppSetting.brevo_webhook_secret || ENV["BREVO_WEBHOOK_SECRET"]
      return if Rails.env.test? && secret.blank?

      raise ArgumentError, "Brevo webhook secret not configured" if secret.blank?
      raise ArgumentError, "Missing webhook signature" if signature.blank?

      # Brevo uses HMAC-SHA256 with the secret as key
      expected = OpenSSL::HMAC.hexdigest("SHA256", secret, payload.to_json)
      raise ArgumentError, "Invalid webhook signature" unless ActiveSupport::SecurityUtils.secure_compare(signature, expected)
    end
  end
end
