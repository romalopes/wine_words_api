require "rails_helper"

# Contract spec for the lean review card (issue #220): the payload the React
# ReviewCard renders, including the wine-derived grapes/regions the listings
# now preload in bulk instead of querying per row. The serializer returns a
# symbol-keyed hash — `render json:` stringifies it on the way out.
RSpec.describe ReviewListSerializer do
  let(:country) { Country.create!(name: "Serialiserville", slug: "serialiserville", code: "SV") }
  let(:region) { Region.create!(name: "Serializer Region", slug: "serializer-region", country: country) }
  let(:grape) { Grape.create!(name: "Serializer Grape", slug: "serializer-grape") }
  let(:producer) { Producer.create!(name: "Serializer Producer") }
  let(:wine) do
    Wine.create!(name: "Serializer Wine", producer: producer, color: "Red").tap do |record|
      WineGrape.create!(wine: record, grape: grape)
      WineRegion.create!(wine: record, region: region)
    end
  end
  let(:vintage) { Vintage.create!(wine: wine, year: 2019) }
  let(:user) { User.create!(first_name: "Card", email: "card-serializer@example.com", password: "password123") }
  let(:review) do
    Review.create!(vintage: vintage, user: user, title: "Card review",
                   comment: "Tasting note", score: 90, status: "published")
  end

  def payload_for(record)
    described_class.new(record, "https://api.example.com").as_json
  end

  it "ships the wine context, grapes, regions and like fields" do
    payload = payload_for(review)

    expect(payload[:wine_name]).to eq("Serializer Wine")
    expect(payload[:wine_slug]).to eq(wine.slug)
    expect(payload[:vintage_year]).to eq(2019)
    expect(payload[:grapes]).to include(hash_including(slug: "serializer-grape"))
    expect(payload[:regions]).to include(hash_including(slug: "serializer-region"))
    expect(payload[:likes_count]).to eq(0)
    expect(payload[:liked_by_current_user]).to be(false)
  end

  it "marks liked_by_current_user from the preloaded liked set" do
    expect(payload_for(review)[:liked_by_current_user]).to be(false)

    liked = described_class.new(review, "https://api.example.com", liked_ids: [ review.id ]).as_json

    expect(liked[:liked_by_current_user]).to be(true)
  end

  it "truncates the comment preview to 50 characters" do
    review.update!(comment: "a" * 80)

    expect(payload_for(review)[:comment].length).to eq(50)
  end

  it "answers a review of an imageless wine without touching storage" do
    # No wine images anywhere: the fallback chain (primary_image -> wine image)
    # must end in nil, not a storage error.
    expect(payload_for(review)[:wine_image]).to be_nil
    expect(payload_for(review)[:images]).to eq([])
  end
end
