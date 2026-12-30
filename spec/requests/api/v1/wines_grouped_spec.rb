require "rails_helper"

RSpec.describe "Wine list query efficiency", type: :request do
  let(:producer) { Producer.create!(name: "List Estate") }

  def make_wine(name)
    wine = Wine.create!(name: name, color: "Red", producer: producer)
    image = wine.images.create!
    image.file.attach(io: File.open(Rails.root.join("spec/fixtures/files/logo.png")), filename: "logo.png", content_type: "image/png")
    wine
  end

  def make_taste_parameter(slug, label)
    TasteParameter.create!(slug: slug, label: label, label_1: "Low", label_2: "Medium (-)",
                           label_3: "Medium", label_4: "Medium (+)", label_5: "High")
  end

  def capture_queries(path, params = {})
    queries = []
    callback = ->(*args) { queries << args.last[:sql] unless args.last[:cached] || args.last[:name] == "SCHEMA" }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      get path, params: params
    end
    expect(response).to have_http_status(:ok)
    queries
  end

  it "uses seven queries for uncategorised cards with grapes and images" do
    wine = make_wine("Round Trip Wine")
    wine.grapes << Grape.create!(name: "Test Shiraz", color: "red")
    Vintage.create!(wine: wine, year: 2020)
    Vintage.create!(wine: wine, year: 2021)
    queries = capture_queries("/api/v1/wines/grouped")
    card = JSON.parse(response.body).first.fetch("wines").first
    expect(card["vintages_count"]).to eq(2)
    expect(card["images"].size).to eq(1)
    expect(card.keys).not_to include("parameters")
    expect(queries.grep(/FROM "active_storage_(?:attachments|blobs)"/)).to be_empty
    expect(queries.grep(/SELECT COUNT\(\*\).*FROM "vintages"/)).to be_empty
    expect(queries.grep(/\ASELECT/i).size).to eq(7)
  end

  it "selects only the card columns so the prompt text is never loaded" do
    wine = make_wine("Prompted Wine")
    wine.update!(prompt: "A long cellar note that list cards never render")

    grouped_queries = capture_queries("/api/v1/wines/grouped")
    grouped_card = JSON.parse(response.body).first.fetch("wines").first
    list_queries = capture_queries("/api/v1/wines")
    list_card = JSON.parse(response.body).first

    expect(grouped_card).to include("name" => "Prompted Wine", "slug" => wine.slug,
                                    "vintages_count" => 0)
    expect(list_card).to include("name" => "Prompted Wine", "slug" => wine.slug)
    expect(list_card["parameters"]).to eq([])
    expect(grouped_queries.grep(/wines"\."prompt"/)).to be_empty
    expect(list_queries.grep(/wines"\."prompt"/)).to be_empty
    expect(grouped_queries.grep(/SELECT "wines"\.\*/)).to be_empty
    expect(list_queries.grep(/SELECT "wines"\.\*/)).to be_empty
  end

  it "omits taste parameters from grouped cards without querying them" do
    acidity = make_taste_parameter("acidity", "Acidity")
    body = make_taste_parameter("body", "Body")
    wine = make_wine("Structured Wine")
    WineTasteParameter.create!(wine: wine, taste_parameter: acidity, score: 3)
    WineTasteParameter.create!(wine: wine, taste_parameter: body, score: 4)
    make_wine("Second Structured Wine")

    queries = capture_queries("/api/v1/wines/grouped")
    card = JSON.parse(response.body).first.fetch("wines").first
    expect(card.keys).to eq(%w[id slug name color sparkling category producer grapes regions
                               vintages_count likes_count liked_by_current_user images])
    expect(queries.grep(/FROM "wine_taste_parameters"/)).to be_empty
    expect(queries.grep(/FROM "taste_parameters"/)).to be_empty
  end

  it "batches taste parameters for the paginated list" do
    acidity = make_taste_parameter("acidity", "Acidity")
    body = make_taste_parameter("body", "Body")
    wine = make_wine("Structured Wine")
    WineTasteParameter.create!(wine: wine, taste_parameter: acidity, score: 3)
    WineTasteParameter.create!(wine: wine, taste_parameter: body, score: 4)
    other = make_wine("Second Structured Wine")
    WineTasteParameter.create!(wine: other, taste_parameter: acidity, score: 5)

    queries = capture_queries("/api/v1/wines", { page: 1, per_page: 20 })
    cards = JSON.parse(response.body).fetch("items").index_by { |card| card["name"] }
    expect(cards["Structured Wine"]["parameters"].size).to eq(2)
    expect(cards["Second Structured Wine"]["parameters"].size).to eq(1)
    expect(cards["Structured Wine"]["parameters"].first["taste_parameter_slug"]).to eq("acidity")
    expect(cards["Structured Wine"]["parameters"].first["score"]).to be_nil
    expect(queries.grep(/FROM "wine_taste_parameters"/).size).to eq(1)
    expect(queries.grep(/FROM "taste_parameters"/).size).to eq(1)
  end

  it "caps category cards while preserving totals and multi-category membership" do
    wines = 3.times.map { |i| make_wine("Wine #{i}") }
    category = Category.create!(name: "Featured")
    second = Category.create!(name: "Classic")
    wines.each { |wine| wine.categories << category }
    wines.first.categories << second
    make_wine("Uncategorised Wine")

    capture_queries("/api/v1/wines/grouped", { per_group: 1 })
    groups = JSON.parse(response.body).index_by { |group| group["category"] }
    expect(groups["Featured"]["count"]).to eq(3)
    expect(groups["Featured"]["wines"].map { |wine| wine["name"] }).to eq([ "Wine 0" ])
    expect(groups["Classic"]["count"]).to eq(1)
    expect(groups["Uncategorised"]["count"]).to eq(1)
    expect(groups["Featured"]["wines"].first["images"].size).to eq(1)
    # The multi-category wine is carded once and repeated in each group.
    expect(groups["Classic"]["wines"].first).to eq(groups["Featured"]["wines"].first)
  end

  it "loads group header categories from the preloaded association" do
    category = Category.create!(name: "Featured")
    second = Category.create!(name: "Classic")
    wine = make_wine("Multi Category Wine")
    wine.categories << category
    wine.categories << second
    make_wine("Uncategorised Wine")

    queries = capture_queries("/api/v1/wines/grouped")
    groups = JSON.parse(response.body).index_by { |group| group["category"] }
    expect(groups.keys).to contain_exactly("Classic", "Featured", "Uncategorised")
    expect(queries.grep(/FROM "categories"/).size).to eq(1)
  end

  [ "/api/v1/wines/grouped", "/api/v1/wines" ].each do |path|
    it "batches image and category queries for #{path}" do
      category = Category.create!(name: "Featured")
      3.times { |i| make_wine("Wine #{i}").categories << category }
      queries = capture_queries(path, { page: 1, per_page: 2 })
      %w[images active_storage_attachments active_storage_blobs categories].each do |table|
        expect(queries.grep(/FROM "#{table}"/).size).to be <= 1
      end
    end
  end
end
