class Api::V1::SubscriptionsController < ApplicationController
  audit_actions :create, :update, :destroy

  def log_description
    "#{audit_verb} subscription \"#{@subscription.name}\""
  end

  def log_objects
    [ @subscription ].compact
  end

  # Public read of visible+active plans; Admins also see hidden/inactive ones.
  skip_before_action :authenticate_user!, only: :index

  # GET /api/v1/subscriptions
  def index
    subs = policy_scope(Subscription)
    subs = subs.includes(subscription_subscription_features: :subscription_feature)
    render json: subs.by_position.map { |s| subscription_json(s) }
  end

  # GET /api/v1/subscriptions/:id
  def show
    sub = Subscription.includes(subscription_subscription_features: :subscription_feature).find(params[:id])
    authorize sub
    render json: subscription_json(sub)
  end

  # POST /api/v1/subscriptions
  def create
    sub = Subscription.new(subscription_params)
    @subscription = sub
    authorize sub
    if sub.save
      render json: subscription_json(sub), status: :created
    else
      render json: { errors: sub.errors.full_messages }, status: :unprocessable_entity
    end
  end

  # PATCH /api/v1/subscriptions/:id
  def update
    sub = Subscription.find(params[:id])
    @subscription = sub
    authorize sub
    if sub.update(subscription_params)
      render json: subscription_json(sub)
    else
      render json: { errors: sub.errors.full_messages }, status: :unprocessable_entity
    end
  end

  # DELETE /api/v1/subscriptions/:id
  # Refuses to destroy plans that have users or history; use active:false / visible:false instead.
  def destroy
    sub = Subscription.find(params[:id])
    @subscription = sub
    authorize sub
    if sub.destroy
      head :no_content
    else
      render json: { errors: sub.errors.full_messages }, status: :unprocessable_entity
    end
  end

  private

  def subscription_params
    params.require(:subscription).permit(
      :name, :slug, :description, :popular, :visible, :active,
      :is_default, :position, :monthly_price_cents, :yearly_price_cents, :currency,
      subscription_subscription_features_attributes: [ :id, :subscription_feature_id, :position, :_destroy ]
    )
  end

  def subscription_json(sub)
    {
      id: sub.id,
      name: sub.name,
      slug: sub.slug,
      description: sub.description,
      popular: sub.popular,
      visible: sub.visible,
      active: sub.active,
      is_default: sub.is_default,
      position: sub.position,
      monthly_price_cents: sub.monthly_price_cents,
      yearly_price_cents: sub.yearly_price_cents,
      currency: sub.currency,
      features: ordered_features(sub).map do |ssf|
        { id: ssf.subscription_feature_id, name: ssf.subscription_feature.name, position: ssf.position }
      end
    }
  end

  # `sub.subscription_subscription_features.order(:position)` bypasses the
  # preload the controller sets up (`includes(subscription_subscription_features:
  # :subscription_feature)`): chaining a scope onto a loaded association runs a
  # fresh statement per plan, and because those rows are new objects each
  # `ssf.subscription_feature` is another query — 19 queries for the 5 seeded
  # plans in the production log. When the association is loaded, sorting the
  # rows in Ruby gives the same `position` order without the round trip
  # (the same trade-off as ImageAttributes#ordered_images).
  def ordered_features(sub)
    rows = sub.subscription_subscription_features
    rows.loaded? ? rows.sort_by(&:position) : rows.order(:position)
  end
end
