class NewsletterConsentEvent < ApplicationRecord
  EVENT_TYPES = %w[subscribed confirmed unsubscribed resubscribed suppressed admin_action].freeze
  SOURCES = %w[public_form signup account_settings admin_import admin_manual provider_webhook confirmation_email unsubscribe_link admin_action].freeze

  belongs_to :newsletter_subscription
  belongs_to :actor, class_name: "User", optional: true

  validates :event_type, inclusion: { in: EVENT_TYPES }
  validates :source, inclusion: { in: SOURCES }
  validates :event_timestamp, presence: true

  # Append-only: prevent updates and deletes
  before_update :prevent_modification
  before_destroy :prevent_modification

  private

  def prevent_modification
    errors.add(:base, "NewsletterConsentEvent is append-only and cannot be modified or deleted")
    throw(:abort)
  end
end
