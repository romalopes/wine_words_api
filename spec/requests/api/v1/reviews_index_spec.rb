require "rails_helper"
require "devise"

# Request specs for Api::V1::ReviewsController#index — the paginated listing
# behind the Reviews tables and the category/source pages.
#
# Focus (issue #220):
#   * the per-row Grape/Region N+1 the list serializer used to fire (the
#     "51 queries" page from production), and
#   * the `per_page`-without-`page` contract: `per_page` implies page 1 instead
#     of silently returning the unpaginated legacy array.
RSpec.describe "Api::V1::Reviews index", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:country) { Country.create!(name: "Indexland", slug: "indexland", code: "IX") }
  let(:region) { Region.create!(name: "Index Region", slug: "index-region", country: country) }
  let(:grape) { Grape.create!(name: "Index Grape", slug: "index-grape") }
  let(:producer) { Producer.create!(name: "Index Producer") }
  let(:wine_a) { Wine.create!(name: "Index Wine A", producer: producer, color: "Red") }
  let(:wine_b) { Wine.create!(name: "Index Wine B", producer: producer, color: "White") }
  let(:vintage_a) { Vintage.create!(wine: wine_a, year: 2020) }
  let(:vintage_b) { Vintage.create!(wine: wine_b, year: 2021) }
  let(:reviewer) do
    User.create!(first_name: "Index", email: "index-reviewer@example.com", password: "password123")
  end

  def create_review(wine, vintage, title)
    Review.create!(vintage: vintage, user: reviewer, title: title,
                   comment: "Tasting note", score: 90, status: "published")
  end

  # Two wines so the Grape/Region preload has to cover several parents: if the
  # listing still queried per row, the counts below would scale with the page.
  before do
    [ wine_a, wine_b ].each do |wine|
      WineGrape.create!(wine: wine, grape: grape)
      WineRegion.create!(wine: wine, region: region)
    end
    create_review(wine_a, vintage_a, "Index review one")
    create_review(wine_b, vintage_b, "Index review two")
    create_review(wine_a, vintage_a, "Index review three")
  end

  describe "GET /api/v1/reviews" do
    it "returns the paginated envelope for a guest" do
      get "/api/v1/reviews", params: { page: 1, per_page: 2 }

      expect(response).to have_http_status(:ok)
      body = response.parsed_body
      expect(body.keys).to include("items", "page", "per_page", "total_count", "total_pages")
      expect(body["page"]).to eq(1)
      expect(body["per_page"]).to eq(2)
      expect(body["total_count"]).to eq(3)
      expect(body["items"].size).to eq(2)
    end

    it "keeps the lean card contract: grapes, regions and the wine context" do
      get "/api/v1/reviews", params: { page: 1, per_page: 2 }

      card = response.parsed_body["items"].first
      expect(card["grapes"]).to include(hash_including("slug" => "index-grape"))
      expect(card["regions"]).to include(hash_including("slug" => "index-region"))
      expect(card).to include("wine_name", "wine_slug", "producer_id", "wine_image")
    end

    # Issue #220: grapes/regions are preloaded once per request instead of once
    # per card — exactly one Grape statement and one Region statement, however
    # large the page, and no per-row author/vintage/wine lookups.
    it "loads grapes and regions once per request, not once per review" do
      queries = []
      callback = ->(*args) { queries << args.last[:sql] }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
        get "/api/v1/reviews", params: { page: 1, per_page: 2 }
      end

      expect(response).to have_http_status(:ok)
      expect(queries.grep(/FROM "grapes"/i).size).to eq(1)
      expect(queries.grep(/FROM "regions"/i).size).to eq(1)
      expect(queries.grep(/SELECT "(?:users|accounts|vintages|wines)"\.\*/)).to be_empty
    end

    it "treats per_page without page as page 1" do
      get "/api/v1/reviews", params: { per_page: 2 }

      body = response.parsed_body
      expect(body).to include("items", "page", "per_page", "total_count", "total_pages")
      expect(body["page"]).to eq(1)
      expect(body["per_page"]).to eq(2)
      expect(body["items"].size).to eq(2)
    end

    it "caps per_page at the paginatable maximum" do
      get "/api/v1/reviews", params: { per_page: 1_000 }

      expect(response.parsed_body["per_page"]).to eq(Api::Paginatable::MAX_PER_PAGE)
    end

    it "keeps the unpaginated legacy array when neither page nor per_page is sent" do
      get "/api/v1/reviews"

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to be_an(Array)
      expect(response.parsed_body.size).to eq(3)
    end

    it "preloads grapes and regions on the `query` search path too" do
      queries = []
      callback = ->(*args) { queries << args.last[:sql] }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
        get "/api/v1/reviews", params: { query: "Index", page: 1, per_page: 2 }
      end

      expect(response).to have_http_status(:ok)
      expect(queries.grep(/FROM "grapes"/i).size).to eq(1)
      expect(queries.grep(/FROM "regions"/i).size).to eq(1)
    end
  end
end
