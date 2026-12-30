require "rails_helper"

RSpec.describe WineListSerializer do
  let(:producer) { Producer.create!(name: "Serializer Estate") }
  let(:wine) { Wine.create!(name: "Serializer Wine", color: "Red", producer: producer) }
  let(:acidity) { make_taste_parameter("acidity", "Acidity") }
  let(:body) { make_taste_parameter("body", "Body") }

  def make_taste_parameter(slug, label)
    TasteParameter.create!(slug: slug, label: label, label_1: "Low", label_2: "Medium (-)",
                           label_3: "Medium", label_4: "Medium (+)", label_5: "High")
  end

  before do
    WineTasteParameter.create!(wine: wine, taste_parameter: acidity, score: 3)
    WineTasteParameter.create!(wine: wine, taste_parameter: body, score: 4)
  end

  it "resolves user linkage once per wine instead of once per taste parameter" do
    user = User.create!(first_name: "Reader", email: "list-reader@example.com",
                        password: "password123")
    allow(wine).to receive(:user_linked?).and_call_original

    json = described_class.new(wine, "http://example.com", {}, user: user).as_json

    expect(wine).to have_received(:user_linked?).once
    expect(json[:parameters].map { |param| param[:taste_parameter_slug] })
      .to contain_exactly("acidity", "body")
    expect(json[:parameters].map { |param| param[:score] }).to eq([ nil, nil ])
  end

  it "omits the parameters key when the caller opts out" do
    json = described_class.new(wine, "http://example.com", {}, include_parameters: false).as_json

    expect(json).not_to have_key(:parameters)
    expect(json.keys).to include(:id, :slug, :name, :vintages_count, :images)
  end

  it "keeps the parameters key for the default callers" do
    json = described_class.new(wine, "http://example.com", {}).as_json

    expect(json[:parameters].size).to eq(2)
  end
end
