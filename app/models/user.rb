class User < ApplicationRecord
  # Search vectors that index this record's values (see SearchVectorDependent).
  include SearchVectorDependent
  SEARCH_VECTOR_ATTRIBUTES = %w[email].freeze

  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable,
         :jwt_authenticatable, jwt_revocation_strategy: JwtDenylist

  enum :account_status, {
    unclaimed: "unclaimed",
    active: "active",
    suspended: "suspended"
  }, default: :active

  # Send Devise e‑mails asynchronously via Active Job
  def send_devise_notification(notification, *args)
    devise_mailer.send(notification, self, *args).deliver_later
  end

  has_many :reviews, dependent: :destroy
  has_many :likes, dependent: :destroy
  has_many :comments, dependent: :destroy
  has_many :user_roles, dependent: :destroy
  has_many :roles, through: :user_roles
  has_many :account_invitations, dependent: :restrict_with_error
  has_many :sent_account_invitations, class_name: "AccountInvitation",
                                        foreign_key: :invited_by_id,
                                        dependent: :nullify,
                                        inverse_of: :invited_by
  has_many :revoked_account_invitations, class_name: "AccountInvitation",
                                           foreign_key: :revoked_by_id,
                                           dependent: :nullify,
                                           inverse_of: :revoked_by
  has_many :billing_customers, dependent: :destroy
  has_many :subscription_changes, dependent: :restrict_with_error
  belongs_to :subscription, optional: true
  has_many :user_subscriptions, dependent: :destroy
  has_one :account, dependent: :destroy, inverse_of: :user, autosave: true
  accepts_nested_attributes_for :account, update_only: true
  before_validation :ensure_account
  before_create :ensure_account
  validates :account, presence: true
  attr_accessor :require_account_names
  validate :account_names_present, if: :require_account_names

  # Names belong to Account; these accessors accept flat registration fields.
  delegate :first_name, :last_name, to: :account, allow_nil: true

  def first_name=(value)
    ensure_account.first_name = value
  end

  def last_name=(value)
    ensure_account.last_name = value
  end

  def display_name
    [ first_name, last_name ].compact_blank.join(" ").presence || email
  end

  # Unclaimed accounts are deliberately created without credentials and must not
  # authenticate until invitation acceptance activates them.
  def active_for_authentication?
    super && active?
  end

  def inactive_message
    return :unclaimed if unclaimed?
    return :suspended if suspended?
    super
  end

  def self.search_by_name_or_email(query)
    users = left_joins(:account).includes(:account)
    if query.present?
      pattern = "%#{sanitize_sql_like(query)}%"
      users = users.where("users.email ILIKE :q OR CONCAT_WS(' ', accounts.first_name, accounts.last_name) ILIKE :q", q: pattern)
    end
    users.order(Arel.sql("LOWER(COALESCE(NULLIF(TRIM(CONCAT_WS(' ', accounts.first_name, accounts.last_name)), ''), users.email)) ASC"), :id)
  end

  # Wine packages owned by this user as the responsible reviewer, and packages
  # this user recorded. Both are nullable on the package, so destroying a user
  # detaches the history instead of deleting it.
  has_many :wine_packages, foreign_key: :reviewer_id, dependent: :nullify
  has_many :created_wine_packages, class_name: "WinePackage",
                                   foreign_key: :created_by_id,
                                   dependent: :nullify
  has_many :created_article_projects, class_name: "ArticleProject", foreign_key: :created_by_id,
                                       dependent: :nullify
  has_many :notifications, foreign_key: :recipient_id, dependent: :destroy
  has_one :notification_preference, class_name: "NotificationPreference", dependent: :destroy
  has_many :push_subscriptions, dependent: :destroy
  has_many :follows, dependent: :destroy
  has_many :followed_producers, through: :follows, source: :followable, source_type: "Producer"
  has_many :followed_wines, through: :follows, source: :followable, source_type: "Wine"
  has_many :followed_reviews, through: :follows, source: :followable, source_type: "Review"
  has_many :followed_articles, through: :follows, source: :followable, source_type: "Article"

  # External authentication identities (Google / Apple / Microsoft / Facebook).
  # The User stays the canonical identity and keeps exactly one Account, one
  # role set and one subscription no matter how many providers are connected.
  has_many :user_identities, dependent: :destroy
  has_many :producer_memberships, dependent: :destroy
  has_many :producers, through: :producer_memberships
  has_many :created_producer_memberships, class_name: "ProducerMembership", foreign_key: "created_by_id", dependent: :nullify

  # Transient flag set when a User is created exclusively through a social
  # provider. Such a user has no password at all (rather than an unknowable
  # random one), so :validatable must not demand one on create. It is never
  # persisted and defaults to false, leaving email/password sign-up untouched.
  attr_accessor :social_signup

  # Virtual attribute for Cloudflare Turnstile token verification.
  # The token is validated in the controller before the user is saved,
  # but it is not persisted to the database.
  attr_accessor :turnstile_token

  # Every new user starts with the "Guest" role and the FREE subscription
  # unless roles were explicitly assigned (e.g. seeded admins).
  after_create :assign_default_role
  after_create :assign_default_subscription

  # Base access roles are mutually exclusive and controlled by the subscription:
  #   FREE subscription  -> "Guest"
  #   any paid subscription -> "Reader"
  # Privileged roles (Reviewer, Admin, Editor) are independent of the
  # subscription and are NEVER touched by subscription changes.
  BASE_ROLES = [ "Guest", "Reader" ].freeze

  # Role checks run dozens of times per request (Pundit policies, serializers
  # and capability predicates such as `wine_manager?` chain several `role?`
  # calls per row). `roles.exists?` fired a fresh query on EVERY call — an
  # N+1 that dominated listing/dashboard latency on the shared production
  # database. `role_names` reads the (association-cached) `roles` set, so the
  # first check loads it once per user instance and every later check is a
  # pure in-memory comparison; the mutators below reset the cache so
  # mid-lifetime role changes stay visible.
  def role?(key)
    name = Role.names[key] || key.to_s
    role_names.include?(name)
  end


  def admin?
    role?(:admin)
  end

  # ---------------------------------------------------------------------------
  # Email verification (see EmailVerificationService / EmailVerification).
  # A user is "pending" while they have an unconsumed verification token.
  # Pending users cannot sign in (feature on) and are locked out entirely once
  # the verification window (EmailVerification.expiration) has passed.
  # ---------------------------------------------------------------------------

  def email_verified?
    email_verified_at.present?
  end

  def email_verification_pending?
    !email_verified? && email_verification_token_digest.present?
  end

  # When the current verification link stops working. nil if nothing pending.
  def email_verification_expires_at
    return nil if email_verification_sent_at.blank?

    email_verification_sent_at + EmailVerification.expiration
  end

  def email_verification_expired?
    return false unless email_verification_pending?

    expires_at = email_verification_expires_at
    expires_at.present? && expires_at < Time.current
  end

  # Generates a fresh one-time token (the raw value is returned once, for the
  # mailer — only its digest is stored), invalidating any previous token and
  # resetting the verification window.
  def generate_email_verification_token!
    raw_token = SecureRandom.urlsafe_base64(32)
    update!(
      email_verification_token_digest: EmailVerificationService.digest_token(raw_token),
      email_verification_sent_at: Time.current,
      email_verified_at: nil
    )
    raw_token
  end

  # Consumes the raw token clicked from the email: marks the address verified
  # and clears the token state. Returns the user on success, nil when the token
  # does not match or the window has expired (caller renders a generic error).
  def consume_email_verification_token(raw_token)
    return nil if raw_token.blank?
    return nil if email_verification_expired?
    return nil if email_verification_token_digest != EmailVerificationService.digest_token(raw_token)

    update!(
      email_verified_at: Time.current,
      email_verification_token_digest: nil,
      email_verification_sent_at: nil
    )
    self
  end

  # "super_admin" is the platform-wide administrator role used to gate
  # sensitive views (e.g. Users & Roles). The system currently has a single
  # "Admin" tier, so super_admin? is an alias for admin?. If a separate
  # SuperAdmin role is ever introduced, change this to role?(:super_admin).
  def super_admin?
    admin?
  end

  def reviewer?
    role?(:reviewer)
  end

  # Content authorship check for analytics self-view exclusion.
  # Wines have no author; only Article/Review authorship excludes self-views.
  ANALYTICS_AUTHOR_TYPES = %w[Article Review].freeze

  def author_of?(content_type, content_id)
    return false unless ANALYTICS_AUTHOR_TYPES.include?(content_type.to_s)
    return false unless content_id.to_i.positive?

    klass = content_type.to_s.constantize
    klass.where(id: content_id.to_i, user_id: id).exists?
  rescue NameError
    false
  end

  # Admins and Editors: the tier that also sees and manages everything
  # (including every wine package, see WinePackageAuthorizable).
  def catalogue_manager?
    admin? || role?(:editor)
  end

  # Admins, Editors and Reviewers may manage the catalogue — wines, vintages,
  # producers, categories and the rest. Anywhere a Reviewer is allowed, an
  # Editor is allowed too: a Reviewer authenticates the wines we review, so they
  # are content managers. Note this is deliberately WIDER than
  # catalogue_manager? (it includes Reviewers).
  def wine_manager?
    catalogue_manager? || reviewer?
  end

  # Wine-package navigation is available to catalogue staff/reviewers and to
  # producer owners/managers. Contributors remain read-only and do not gain
  # access to the producer package workflow.
  def can_access_wine_packages?
    wine_manager? || producer_memberships.managing.exists?
  end

  # ---------------------------------------------------------------------------
  # Comments (see Comments::Permission). Any authenticated user may comment.
  # The Guest role is no longer excluded — anyone signed in can participate.
  # If further gating is needed (e.g. email verification), add it here.
  # ---------------------------------------------------------------------------
  def commenter?
    true
  end

  # Moderation is a separate capability from participation: Editors and Admins
  # may hide/delete anyone's comment (see Comments::Permission).
  def comment_moderator?
    catalogue_manager?
  end

  def role_names
    roles.map { |r| Role.names[r.name.to_s] || r.name.to_s }.sort
  end

  def add_role(role_name)
    role = Role.find_by(name: role_name.to_s)
    return false unless role

    result = user_roles.find_or_create_by!(role: role)
    # `user_roles` writes do not touch the cached `roles` target, so drop it
    # to keep subsequent `role?` checks honest.
    roles.reset
    result
  end

  def remove_role(role_name)
    role = Role.find_by(name: role_name.to_s)
    return false unless role

    user_roles.where(role: role).destroy_all
    roles.reset
    true
  end

  def jwt_payload
    { roles: role_names }
  end

  # Analytics erasure (GDPR Art. 17): anonymize view identities while
  # preserving aggregates. Runs before dependent: :destroy callbacks remove
  # reviews/comments owned by this user.
  before_destroy :anonymize_analytics_events

  def anonymize_analytics_events
    Analytics::Event.anonymize_account!(id)
  end

  # ---- Authentication methods -------------------------------------------
  # A User may authenticate with email/password and/or any number of social
  # providers. These helpers keep that knowledge on the User so the linking
  # rules ("always keep at least one way to sign in") stay provider-agnostic.

  # True when the account can sign in with an email/password pair. Users
  # created purely through a social provider have no encrypted password.
  def password_authentication?
    encrypted_password.present?
  end

  def social_authentication?
    user_identities.exists?
  end

  def authentication_method_count
    (password_authentication? ? 1 : 0) + user_identities.count
  end

  # A user who can only sign in through social providers and holds no password.
  def social_only?
    !password_authentication? && social_authentication?
  end

  # Devise :validatable requires a password whenever the record is new. Social
  # sign-up has no password to give, so it opts out — but only for that one
  # creation via the transient social_signup flag. Existing email/password
  # users (and password changes) keep full password validation.
  def password_required?
    return false if social_signup

    super
  end

  # Apply a subscription to this user. Switches the base access role
  # (Guest <-> Reader) while preserving privileged roles (Reviewer, Admin,
  # Editor). Records subscription history via user_subscriptions.
  #
  # Paid -> paid upgrades change features only and skip role writes entirely.
  #
  # Accepts optional billing metadata so a subscription can be applied from a
  # billing provider (e.g. Stripe) as well as manually by a Admin. The
  # role logic stays provider-independent.
  #
  # When allow_downgrade is false (default), raises Billing::Error if the
  # new subscription has a lower price than the current one. Pass
  # allow_downgrade: true to bypass this check (e.g. for cancellation
  # fallback to the FREE plan or Stripe-confirmed downgrades).
  #
  # Period boundaries: when current_period_start / current_period_end are
  # given (from Stripe subscription data) they are persisted so local history
  # stays aligned with the provider's billing anchors instead of Time.current.
  # The previous row's ended_at uses the captured previous period end, falling
  # back to Time.current for non-provider (manual) changes.
  def apply_subscription!(
    new_subscription,
    billing_provider: "manual",
    provider_subscription_id: nil,
    current_period_start: nil,
    current_period_end: nil,
    previous_period_end: nil,
    allow_downgrade: false
  )
    return if new_subscription.nil?

    if !allow_downgrade && subscription.present? && new_subscription.lower_price_than?(subscription)
      raise Billing::Error, "Downgrade to a lower-priced plan is not allowed."
    end

    Rails.logger.info "[User] apply_subscription! called: user_id=#{id} subscription_id=#{new_subscription.id} billing_provider=#{billing_provider} provider_subscription_id=#{provider_subscription_id} allow_downgrade=#{allow_downgrade}"

    new_base = new_subscription.free? ? "Guest" : "Reader"
    current_base = roles.where(name: BASE_ROLES).pick(:name)
    changing_base = (current_base != new_base)
    Rails.logger.info "[User] apply_subscription!: current_base=#{current_base} new_base=#{new_base} changing_base=#{changing_base}"

    transaction do
      previous_end = previous_period_end
      previous_end ||= user_subscriptions.current.order(:started_at).first&.current_period_end
      user_subscriptions.current.update_all(ended_at: previous_end || Time.current)
      Rails.logger.info "[User] apply_subscription!: ended previous subscriptions for user #{id} (ended_at=#{previous_end || Time.current})"

      new_us = user_subscriptions.create!(
        subscription: new_subscription,
        started_at: current_period_start || Time.current,
        status: :active,
        billing_provider: billing_provider,
        provider_subscription_id: provider_subscription_id,
        current_period_start: current_period_start,
        current_period_end: current_period_end
      )
      Rails.logger.info "[User] apply_subscription!: created user_subscription id=#{new_us.id} for user #{id}"

      if changing_base
        roles.delete(Role.where(name: BASE_ROLES))
        roles << Role.find_or_create_by!(name: new_base)
        Rails.logger.info "[User] apply_subscription!: changed base role from #{current_base} to #{new_base}"
      end

      update!(subscription: new_subscription)
    end

    Rails.logger.info "[User] apply_subscription! completed: user #{id} now on subscription #{new_subscription.id}"
  end

  # --- Account lifecycle (issue #195) ----------------------------------------
  # Soft deletion keeps every row and only stamps `deleted_at`; hard deletion
  # is handled by AccountDeletionService. Scopes are explicit — no default_scope.

  scope :not_deleted, -> { where(deleted_at: nil) }
  scope :deleted, -> { where.not(deleted_at: nil) }

  def deleted?
    deleted_at.present?
  end

  # Soft-delete: stamp deleted_at and revoke active sessions. Idempotent.
  def soft_delete!
    return false if deleted?

    transaction do
      lock!
      return false if deleted?
      update!(deleted_at: Time.current)
      revoke_sessions!
      NewsletterSubscription.detach_from_user(self)
    end
    true
  end

  # Reactivate a soft-deleted account. Idempotent.
  def reactivate!
    return false unless deleted?

    transaction do
      lock!
      return false unless deleted?
      update!(deleted_at: nil)
    end
    true
  end

  private

  def email_required?
    !unclaimed?
  end

  def password_required?
    # Skip password requirement for:
    # 1. Social sign-ups (transient flag, no password provided)
    # 2. Unclaimed users with no password (email-only records)
    return false if social_signup
    return false if unclaimed? && encrypted_password.blank?

    super
  end

  def ensure_account
    account || build_account
  end

  def account_names_present
    errors.add(:first_name, "can't be blank") if first_name.blank?
    errors.add(:last_name, "can't be blank") if last_name.blank?
  end

  def assign_default_role
    roles << Role.find_or_create_by!(name: "Guest") if roles.empty?
  end

  def assign_default_subscription
    default_sub = Subscription.default
    return unless default_sub
    return if subscription_id.present?

    update_column(:subscription_id, default_sub.id)
    user_subscriptions.create!(subscription: default_sub, started_at: Time.current, status: :active)
  end

  private

  # Both vectors index their author's display name.
  def search_reindex_targets
    { "Review" => Review.where(user_id: id).pluck(:id), "Article" => Article.where(user_id: id).pluck(:id) }
  end

  def revoke_sessions!
    # Revoke the JWT that was used for this request (the denylist matches on
    # exact jti). Broader server-side enforcement of deleted accounts happens
    # in ApplicationController#reject_deleted_user!.
    jti = jwt_claims["jti"] if respond_to?(:jwt_claims) && jwt_claims
    JwtDenylist.create!(jti:, exp: Time.current + 1.week) if jti
  end
end
