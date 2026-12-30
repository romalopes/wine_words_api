class NewsletterSubscription < ApplicationRecord
  STATUSES = %w[pending subscribed unsubscribed suppressed].freeze
  SOURCES = %w[public_form signup account_settings admin_import admin_manual].freeze
  SYNC_STATUSES = %w[never_synced synced failed pending].freeze

  belongs_to :user, optional: true
  has_many :consent_events, class_name: "NewsletterConsentEvent", dependent: :destroy

  before_validation :normalize_email
  validates :email, presence: true, uniqueness: true
  validates :status, inclusion: { in: STATUSES }
  validates :source, inclusion: { in: SOURCES }
  validates :sync_status, inclusion: { in: SYNC_STATUSES }

  scope :eligible_for_campaign, -> { where(status: "subscribed") }
  scope :pending_confirmation, -> { where(status: "pending") }
  scope :unsubscribed, -> { where(status: "unsubscribed") }
  scope :suppressed, -> { where(status: "suppressed") }
  scope :for_user, ->(user) { where(user_id: user.id) }
  scope :for_email, ->(email) { where(email: Newsletter::EmailNormalizer.normalize(email)) }

  scope :needs_sync, -> { where(status: "subscribed").where(sync_status: [ "never_synced", "failed" ]) }
  scope :synced, -> { where(sync_status: "synced") }
  scope :sync_failed, -> { where(sync_status: "failed") }

  # Handle user soft deletion - preserve subscription but detach user_id
  def self.detach_from_user(user)
    where(user_id: user.id).update_all(user_id: nil)
  end

  # State transitions
  def confirm!(raw_token)
    return false unless pending?
    return false if confirmation_expired?
    return false unless Newsletter::TokenGenerator.token_matches?(raw_token, confirmation_token_digest)

    transaction do
      update!(
        status: "subscribed",
        confirmed_at: Time.current,
        consented_at: Time.current,
        confirmation_token_digest: nil,
        confirmation_sent_at: nil
      )
      record_consent_event("confirmed", "confirmation_email")
    end
    true
  end

  def unsubscribe!(raw_token = nil)
    return false unless subscribed? || pending?

    # If token provided, verify it (for one-click unsubscribe)
    if raw_token.present?
      return false unless Newsletter::TokenGenerator.token_matches?(raw_token, unsubscribe_token_digest)
    end

    transaction do
      update!(
        status: "unsubscribed",
        unsubscribed_at: Time.current,
        unsubscribe_token_digest: nil
      )
      record_consent_event("unsubscribed", "unsubscribe_link")
    end
    true
  end

  def resubscribe!
    return false unless unsubscribed?

    raw_token = Newsletter::TokenGenerator.generate_raw_token
    transaction do
      update!(
        status: "pending",
        confirmation_token_digest: Newsletter::TokenGenerator.digest_token(raw_token),
        confirmation_sent_at: Time.current,
        consented_at: nil,
        unsubscribed_at: nil
      )
      record_consent_event("resubscribed", "account_settings")
    end
    raw_token
  end

  def suppress!(reason = "admin_action")
    return false if suppressed?

    # Map internal reasons to valid sources
    source_map = {
      "bounce" => "provider_webhook",
      "complaint" => "provider_webhook",
      "admin_action" => "admin_action"
    }
    source = source_map[reason] || reason

    transaction do
      update!(status: "suppressed")
      record_consent_event("suppressed", source)
    end
    true
  end

  def reactivate!(actor: nil)
    return false unless suppressed?

    transaction do
      update!(status: "pending")
      record_consent_event("admin_action", "admin_manual", actor: actor)
    end
    true
  end

  def confirmation_expired?
    return false if confirmation_sent_at.blank?
    confirmation_sent_at < 24.hours.ago
  end

  def pending?
    status == "pending"
  end

  def subscribed?
    status == "subscribed"
  end

  def unsubscribed?
    status == "unsubscribed"
  end

  def suppressed?
    status == "suppressed"
  end

  def eligible_for_campaign?
    subscribed?
  end

  def generate_confirmation_token!
    raw_token = Newsletter::TokenGenerator.generate_raw_token
    update!(
      confirmation_token_digest: Newsletter::TokenGenerator.digest_token(raw_token),
      confirmation_sent_at: Time.current
    )
    raw_token
  end

  def generate_unsubscribe_token!
    raw_token = Newsletter::TokenGenerator.generate_raw_token
    update!(unsubscribe_token_digest: Newsletter::TokenGenerator.digest_token(raw_token))
    raw_token
  end

  def link_to_user(user)
    return false if user_id.present?
    return false unless email == Newsletter::EmailNormalizer.normalize(user.email)
    return false if unsubscribed? || suppressed?

    update!(user_id: user.id)
    true
  end

  def record_consent_event(event_type, source, actor: nil, evidence_metadata: {})
    consent_events.create!(
      event_type: event_type,
      source: source,
      consent_version: "v1",
      event_timestamp: Time.current,
      evidence_metadata: evidence_metadata.compact,
      actor: actor
    )
  end

  private

  def normalize_email
    self.email = Newsletter::EmailNormalizer.normalize(email) if email.present?
  end
end
