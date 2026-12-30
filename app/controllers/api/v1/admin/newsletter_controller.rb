class Api::V1::Admin::NewsletterController < ApplicationController
  before_action :authenticate_user!
  before_action :authorize_admin_or_editor!

  # GET /api/v1/admin/newsletter/dashboard
  def dashboard
    stats = {
      total_subscribers: NewsletterSubscription.eligible_for_campaign.count,
      pending_confirmations: NewsletterSubscription.pending_confirmation.count,
      unsubscribed: NewsletterSubscription.unsubscribed.count,
      suppressed: NewsletterSubscription.suppressed.count,
      never_synced: NewsletterSubscription.where(sync_status: "never_synced").count,
      synced: NewsletterSubscription.synced.count,
      sync_failed: NewsletterSubscription.sync_failed.count,
      pending_sync: NewsletterSubscription.where(sync_status: "pending").count,
      last_synced_at: NewsletterSubscription.synced.maximum(:last_synced_at),
      oldest_failed_sync: NewsletterSubscription.sync_failed.minimum(:updated_at)
    }

    render json: stats
  end

  # GET /api/v1/admin/newsletter/subscriptions
  def index
    subscriptions = NewsletterSubscription.all

    # Filter by status
    subscriptions = subscriptions.where(status: params[:status]) if params[:status].present? && NewsletterSubscription::STATUSES.include?(params[:status])

    # Filter by sync status
    subscriptions = subscriptions.where(sync_status: params[:sync_status]) if params[:sync_status].present? && NewsletterSubscription::SYNC_STATUSES.include?(params[:sync_status])

    # Search by email
    subscriptions = subscriptions.for_email(params[:email]) if params[:email].present?

    # Order
    subscriptions = subscriptions.order(created_at: :desc)

    # Pagination
    page = (params[:page] || 1).to_i
    per_page = (params[:per_page] || 25).to_i.clamp(1, 100)
    total = subscriptions.count
    subscriptions = subscriptions.limit(per_page).offset((page - 1) * per_page)

    render json: {
      subscriptions: subscriptions.map { |s| subscription_json(s) },
      pagination: {
        page: page,
        per_page: per_page,
        total: total,
        total_pages: (total.to_f / per_page).ceil
      }
    }
  end

  # GET /api/v1/admin/newsletter/subscriptions/:id
  def show
    subscription = NewsletterSubscription.find(params[:id])
    render json: subscription_detail_json(subscription)
  end

  # POST /api/v1/admin/newsletter/sync
  def sync
    # Trigger sync for all subscriptions that need it
    count = NewsletterSubscription.needs_sync.count

    NewsletterSubscription.needs_sync.find_each do |subscription|
      Newsletter::SyncSubscriptionJob.perform_later(subscription.id)
    end

    render json: { status: "started", queued: count }
  end

  # GET /api/v1/admin/newsletter/sync_logs
  def sync_logs
    logs = NewsletterSubscription.where.not(sync_status: "never_synced")
                                 .order(updated_at: :desc)
                                 .limit(100)

    render json: logs.map { |s| sync_log_json(s) }
  end

  private

  def authorize_admin_or_editor!
    return if current_user.admin? || current_user.editor?

    render json: { error: "Unauthorized" }, status: :forbidden
  end

  def subscription_json(subscription)
    {
      id: subscription.id,
      email: subscription.email,
      status: subscription.status,
      source: subscription.source,
      sync_status: subscription.sync_status,
      last_synced_at: subscription.last_synced_at,
      confirmed_at: subscription.confirmed_at,
      unsubscribed_at: subscription.unsubscribed_at,
      user_id: subscription.user_id,
      created_at: subscription.created_at,
      updated_at: subscription.updated_at
    }
  end

  def subscription_detail_json(subscription)
    subscription_json(subscription).merge(
      consent_events: subscription.consent_events.order(event_timestamp: :desc).map { |e| consent_event_json(e) }
    )
  end

  def consent_event_json(event)
    {
      id: event.id,
      event_type: event.event_type,
      source: event.source,
      event_timestamp: event.event_timestamp,
      consent_version: event.consent_version,
      evidence_metadata: event.evidence_metadata,
      actor_id: event.actor_id,
      created_at: event.created_at
    }
  end

  def sync_log_json(subscription)
    {
      id: subscription.id,
      email: subscription.email,
      status: subscription.status,
      sync_status: subscription.sync_status,
      last_synced_at: subscription.last_synced_at,
      updated_at: subscription.updated_at
    }
  end
end
