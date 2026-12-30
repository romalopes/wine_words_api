require "rails_helper"
require "devise"

RSpec.describe "Api::V1::Subscriptions", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:admin) do
    user = User.create!(first_name: "Admin", email: "admin@example.com", password: "password123")
    user.roles << Role.find_or_create_by!(name: "Admin")
    user
  end

  let(:regular_user) do
    User.create!(first_name: "Regular", email: "regular@example.com", password: "password123")
  end

  before do
    # Ensure the test DB has subscription plans (idempotent seeds).
    load Rails.root.join("db/seeds/subscriptions.rb")
  end

  def subscription(name)
    Subscription.find_by!(name: name)
  end

  describe "GET /api/v1/subscriptions" do
    it "is public and returns only visible+active plans with features" do
      get "/api/v1/subscriptions"
      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)
      expect(body.map { |s| s["name"] }).to contain_exactly("FREE", "Consumer", "Trade", "Distributor", "Retail")
      consumer = body.find { |s| s["name"] == "Consumer" }
      expect(consumer["popular"]).to be(true)
      expect(consumer).to have_key("features")
      expect(consumer["yearly_price_cents"]).to eq(700)
    end

    it "hides inactive/hidden subscriptions from the public" do
      sub = subscription("Consumer")
      sub.update!(visible: false)
      get "/api/v1/subscriptions"
      body = JSON.parse(response.body)
      expect(body.map { |s| s["name"] }).not_to include("Consumer")
    end

    it "shows all subscriptions (incl. hidden) to an admin" do
      subscription("Consumer").update!(visible: false)
      sign_in admin
      get "/api/v1/subscriptions"
      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body).map { |s| s["name"] }).to include("Consumer")
    end

    it "loads every plan's features in one batch, ordered by position" do
      # Regression guard for the production log: `.order(:position)` on the
      # association bypassed the preload and issued one
      # `subscription_subscription_features WHERE subscription_id = $1` per plan
      # plus one `subscription_features WHERE id = $1 LIMIT 1` per feature
      # (19 queries for the 5 seeded plans).
      queries = []
      callback = ->(*args) { queries << args.last[:sql] unless args.last[:cached] }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
        get "/api/v1/subscriptions"
      end

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)
      consumer = body.find { |s| s["name"] == "Consumer" }
      positions = consumer["features"].map { |f| f["position"] }
      expect(positions).to eq(positions.sort)
      expect(queries.grep(/FROM "subscription_subscription_features"/).size).to eq(1)
      expect(queries.grep(/FROM "subscription_features"/).size).to eq(1)
    end
  end

  describe "creation / update (admin only)" do
    it "forbids non-admins from creating" do
      sign_in regular_user
      post "/api/v1/subscriptions", params: { subscription: { name: "Test", slug: "test" } }, as: :json
      expect(response).to have_http_status(:forbidden)
    end

    it "allows an admin to create a plan with nested features" do
      sign_in admin
      feature = SubscriptionFeature.find_by!(slug: "full-archive-access")
      post "/api/v1/subscriptions",
           params: { subscription: {
             name: "Premium", slug: "premium", yearly_price_cents: 100_00,
             subscription_subscription_features_attributes: [
               { subscription_feature_id: feature.id, position: 0 }
             ]
           } }, as: :json

      expect(response).to have_http_status(:created)
      body = JSON.parse(response.body)
      expect(body["name"]).to eq("Premium")
      expect(body["features"].map { |f| f["id"] }).to include(feature.id)
    end

    it "allows an admin to update a plan" do
      sign_in admin
      patch "/api/v1/subscriptions/#{subscription('Consumer').id}",
            params: { subscription: { yearly_price_cents: 80_00 } }, as: :json
      expect(response).to have_http_status(:ok)
      expect(subscription("Consumer").reload.yearly_price_cents).to eq(80_00)
    end
  end

  describe "DELETE /api/v1/subscriptions/:id" do
    it "refuses to destroy a plan with assigned users" do
      sign_in admin
      consumer = subscription("Consumer")
      target = User.create!(first_name: "Target", email: "target@example.com", password: "password123")
      target.apply_subscription!(consumer)

      delete "/api/v1/subscriptions/#{consumer.id}"
      expect(response).to have_http_status(:unprocessable_entity)
      expect(Subscription.exists?(consumer.id)).to be true
    end

    it "destroys an unused plan" do
      sign_in admin
      sub = Subscription.create!(name: "Junk", slug: "junk", yearly_price_cents: 50_00)
      delete "/api/v1/subscriptions/#{sub.id}"
      expect(response).to have_http_status(:no_content)
      expect(Subscription.exists?(sub.id)).to be false
    end
  end
end
