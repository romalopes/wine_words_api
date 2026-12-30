require "rails_helper"

# The three dashboard reports are cached for 60 seconds (ReportsController
# REPORT_CACHE_TTL). Cache keys are scoped to the user, the resolved period
# window and the params each endpoint actually reads, so:
#   - a repeated identical request does not re-run the service;
#   - different users / periods / pages never share an entry.
RSpec.describe "Analytics report caching", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:cache_store) { ActiveSupport::Cache::MemoryStore.new }
  let(:admin) { create_user("admin", "Admin") }
  let(:second_admin) { create_user("admin2", "Admin") }
  let(:article) do
    Article.create!(title: "Cache Article #{SecureRandom.hex(3)}", user: admin,
                    status: "published", published_at: Time.current - 2.days)
  end

  before do
    allow(Rails).to receive(:cache).and_return(cache_store)
Analytics::Event.create!(viewable_type: "Article", viewable_id: article.id,
                             identity: "visitor:bbbbbbbb-0000-4000-8000-000000000001",
                             viewed_at: Time.current - 1.day, accepted: true, source: "web")
  end

  def create_user(prefix, role)
    user = User.create!(first_name: "Cache #{prefix} #{SecureRandom.hex(2)}",
                        email: "cache-#{prefix}-#{SecureRandom.hex(4)}@example.com",
                        password: "password123")
    user.roles << Role.find_or_create_by!(name: role)
    user
  end



  it "serves a repeated identical summary request from the cache" do
    sign_in admin
    allow(Analytics::Summary).to receive(:call).and_call_original

    get "/api/v1/analytics/summary", params: { period: "30d" }
    expect(response).to have_http_status(:ok)
    body = response.parsed_body

    get "/api/v1/analytics/summary", params: { period: "30d" }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq(body)
    expect(Analytics::Summary).to have_received(:call).once
  end

  it "serves repeated top_content and timeseries requests from the cache" do
    sign_in admin
    allow(Analytics::TopContent).to receive(:call).and_call_original
    allow(Analytics::Timeseries).to receive(:call).and_call_original

    get "/api/v1/analytics/top_content", params: { period: "30d", sort: "views", direction: "desc", page: 1, per_page: 20, include_zero_views: "true" }
    expect(response).to have_http_status(:ok)
    get "/api/v1/analytics/top_content", params: { period: "30d", sort: "views", direction: "desc", page: 1, per_page: 20, include_zero_views: "true" }
    expect(response).to have_http_status(:ok)

    get "/api/v1/analytics/timeseries", params: { period: "30d", grouping: "day" }
    expect(response).to have_http_status(:ok)
    get "/api/v1/analytics/timeseries", params: { period: "30d", grouping: "day" }
    expect(response).to have_http_status(:ok)
    expect(Analytics::TopContent).to have_received(:call).once
    expect(Analytics::Timeseries).to have_received(:call).once
  end

  it "never shares a cache entry between users" do
    allow(Analytics::Summary).to receive(:call).and_call_original

    sign_in admin
    get "/api/v1/analytics/summary", params: { period: "30d" }
    expect(response).to have_http_status(:ok)

    sign_out admin
    sign_in second_admin
    get "/api/v1/analytics/summary", params: { period: "30d" }
    expect(response).to have_http_status(:ok)
    expect(Analytics::Summary).to have_received(:call).twice
  end

  it "keys top_content on the pagination params" do
    sign_in admin
    allow(Analytics::TopContent).to receive(:call).and_call_original

    base = { period: "30d", sort: "views", direction: "desc", per_page: 5, include_zero_views: "true" }

    get "/api/v1/analytics/top_content", params: base.merge(page: 1)
    expect(response).to have_http_status(:ok)

    # Cache hit: same page again.
    get "/api/v1/analytics/top_content", params: base.merge(page: 1)
    expect(response).to have_http_status(:ok)

    # Different page → different key → service runs again.
    get "/api/v1/analytics/top_content", params: base.merge(page: 2)
    expect(response).to have_http_status(:ok)
    expect(Analytics::TopContent).to have_received(:call).twice
  end

  it "keys top_content on the zero-view filter" do
    sign_in admin
    allow(Analytics::TopContent).to receive(:call).and_call_original

    base = { period: "30d", sort: "views", direction: "desc", page: 1, per_page: 20 }
    get "/api/v1/analytics/top_content", params: base.merge(include_zero_views: "true")
    expect(response).to have_http_status(:ok)
    get "/api/v1/analytics/top_content", params: base.merge(include_zero_views: "false")
    expect(response).to have_http_status(:ok)
    expect(Analytics::TopContent).to have_received(:call).twice
  end

  it "keys the reports on the resolved period" do
    sign_in admin
    allow(Analytics::Summary).to receive(:call).and_call_original

    get "/api/v1/analytics/summary", params: { period: "30d" }
    expect(response).to have_http_status(:ok)

    get "/api/v1/analytics/summary", params: { period: "7d" }
    expect(response).to have_http_status(:ok)
    expect(Analytics::Summary).to have_received(:call).twice
  end
end
