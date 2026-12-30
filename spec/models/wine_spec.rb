require 'rails_helper'

# Model specs for the `generate_slug` callback on Wine.
#
# Wines are addressed by their slug in the public JSON API (the
# serializer emits `id: wine.slug`), so the auto-generation logic has
# to be reliable. These specs cover the four behaviours that matter:
# blank-name pass-through, simple parameterization, respect for an
# explicit slug, and disambiguation when the desired slug is already
# taken.
RSpec.describe Wine, type: :model do
  describe "#generate_slug callback" do
    context "when the name is blank" do
      it "leaves the slug nil (validation will reject the record)" do
        wine = described_class.new(name: "", color: "Red", prompt: "x")
        expect { wine.valid? }.not_to change { wine.slug }
        expect(wine.slug).to be_nil
      end
    end

    context "when the name is provided and the slug is blank" do
      it "parameterizes the name into the slug" do
        wine = described_class.create!(
          name: "Penfolds Bin 389",
          color: "Red",
          prompt: "x",
        )
        expect(wine.slug).to eq("penfolds-bin-389")
      end

      it "strips punctuation and downcases" do
        wine = described_class.create!(
          name: "Château d'Yquem!",
          color: "Dessert",
          prompt: "x",
        )
        # Rails' `parameterize` keeps alphanumerics, replaces every
        # other run with a single dash and trims trailing dashes.
        expect(wine.slug).to eq("chateau-d-yquem")
      end

      it "collapses runs of non-alphanumerics into single dashes" do
        wine = described_class.create!(
          name: "Foo  --  Bar   Baz",
          color: "Red",
          prompt: "x",
        )
        expect(wine.slug).to eq("foo-bar-baz")
      end
    end

    context "when the caller has already set a slug" do
      it "does not overwrite the explicit slug" do
        wine = described_class.create!(
          slug: "custom-slug",
          name: "Some Wine",
          color: "Red",
          prompt: "x",
        )
        expect(wine.slug).to eq("custom-slug")
      end
    end

    context "when the desired slug is already taken by another wine" do
      it "appends a numeric suffix to disambiguate" do
        described_class.create!(
          slug: "shared",
          name: "First Wine",
          color: "Red",
          prompt: "x",
        )
        second = described_class.create!(
          name: "Shared",
          color: "Red",
          prompt: "x",
        )
        expect(second.slug).to eq("shared-2")
      end

      it "increments the suffix until a free slug is found" do
        described_class.create!(slug: "crowded", name: "A", color: "Red", prompt: "x")
        described_class.create!(slug: "crowded-2", name: "B", color: "Red", prompt: "x")
        described_class.create!(slug: "crowded-3", name: "C", color: "Red", prompt: "x")
        fourth = described_class.create!(name: "Crowded", color: "Red", prompt: "x")
        expect(fourth.slug).to eq("crowded-4")
      end

      it "ignores the current record when checking for slug collisions" do
        expect(wine.slug).to eq("round-trip")
        # Updating the same record and saving again should not push
        # the slug to `round-trip-2` - the callback's `where.not(id: id)`
        # filter prevents that.
        wine.update!(prompt: "new prompt")
        expect(wine.reload.slug).to eq("round-trip")
      end
    end

        context "when updating" do
      it "does not regenerate the slug when the name changes" do
        original_slug = wine.slug
        wine.update!(name: "A Completely Different Name")
        expect(wine.reload.slug).to eq(original_slug)
      end
    end
  end

  describe "volume selection" do
    it "exposes 750ml as the default volume" do
      expect(Wine::DEFAULT_VOLUME).to eq(750)
      expect(described_class.volume_values).to include(750)
    end

    it "accepts every known bottle size" do
      described_class.volume_values.each do |ml|
        expect(wine).to be_valid
      end
    end

    it "rejects an unknown bottle size" do
      expect(wine).not_to be_valid
            expect(wine.errors[:volume_ml]).to be_present
    end

    it "defaults a blank volume to 750ml (never persisted blank)" do
      expect(wine.volume_ml).to eq(Wine::DEFAULT_VOLUME)
      expect(wine).to be_valid
    end

    it "returns a human label for a known volume" do
      expect(wine.volume_label).to eq("1.5 L")
    end

    it "keeps volume as an integer in the database column" do
      expect(wine.volume_ml).to be_an(Integer)
    end
  end

  describe "required defaults" do
    it "defaults colour to 'White'" do
      expect(described_class.new.color).to eq("White")
    end

    it "defaults closure to 'Cork'" do
      expect(described_class.new.closure).to eq("Cork")
    end

    it "defaults alcohol_percentage to 13.5" do
      expect(described_class.new.alcohol_percentage.to_f).to eq(13.5)
    end

    it "defaults volume_ml to 750" do
      expect(described_class.new.volume_ml).to eq(750)
    end

    it "rejects an invalid closure" do
      expect(wine).not_to be_valid
      expect(wine.errors[:closure]).to be_present
    end

    it "rejects a blank name even when other fields default" do
      expect(wine).not_to be_valid
      expect(wine.errors[:name]).to be_present
    end
  end

  describe "auto-assigned wine profile on create" do
    let(:producer) { Producer.create!(name: "Penfolds", slug: "penfolds") }

    def acidity
      @acidity ||= AutoAssignHelpers.make_taste_parameter("acidity", "Acidity")
    end

    def body_parameter
      @body ||= AutoAssignHelpers.make_taste_parameter("body", "Body")
    end

    it "links a profile whose name is contained in the wine name and copies its scores" do
      profile = AutoAssignHelpers.make_profile("Pinot Noir", [ "Pinot Noir" ], "Red")
      profile.wine_profile_taste_parameters.create!(taste_parameter: acidity, score: 4)
      profile.wine_profile_taste_parameters.create!(taste_parameter: body_parameter, score: 2)

      wine = described_class.create!(name: "Penfolds Pinot Noir", color: "Red", producer: producer)

      expect(wine.wine_profile).to eq(profile)
      expect(wine.wine_taste_parameters.count).to eq(2)
      expect(wine.wine_taste_parameters.find_by(taste_parameter: acidity).score).to eq(4)
      expect(wine.wine_taste_parameters.find_by(taste_parameter: body_parameter).score).to eq(2)
    end

    it "falls back to grape matching when the name does not match" do
      gsm = AutoAssignHelpers.make_profile("GSM", [ "Grenache", "Shiraz", "Muscat" ])
      gsm.wine_profile_taste_parameters.create!(taste_parameter: acidity, score: 3)
      AutoAssignHelpers.make_profile("Riesling")

      wine = described_class.create!(name: "Barossa Blend", color: "Red", producer: producer,
                          grape_ids: gsm.wine_profile_grapes.pluck(:grape_id))

      expect(wine.wine_profile).to eq(gsm)
      expect(wine.wine_taste_parameters.count).to eq(1)
      expect(wine.wine_taste_parameters.find_by(taste_parameter: acidity).score).to eq(3)
    end

    it "leaves the wine untouched when no profile matches" do
      wine = described_class.create!(name: "Mysterious New Cuvée", color: "Red", producer: producer)

      expect(wine.wine_profile).to be_nil
      expect(wine.wine_taste_parameters).to be_empty
    end

    it "honours an explicit wine_profile_id and copies its taste scores" do
      profile = AutoAssignHelpers.make_profile("Pinot Noir")
      profile.wine_profile_taste_parameters.create!(taste_parameter: acidity, score: 4)

      wine = described_class.create!(name: "Explicit Pinot Noir", color: "Red", producer: producer,
                          wine_profile_id: profile.id)

      expect(wine.wine_profile).to eq(profile)
      expect(wine.wine_taste_parameters.find_by(taste_parameter: acidity).score).to eq(4)
    end

    it "does not overwrite taste parameters when the user supplied any" do
      profile = AutoAssignHelpers.make_profile("Pinot Noir")
      profile.wine_profile_taste_parameters.create!(taste_parameter: acidity, score: 4)

      wine = described_class.create!(name: "Existing Pinot Noir", color: "Red", producer: producer,
                          wine_taste_parameters_attributes: [ { taste_parameter_id: acidity.id, score: 1 } ])

      expect(wine.wine_profile).to be_nil
      expect(wine.wine_taste_parameters.pluck(:score)).to eq([ 1 ])
    end
  end
end
