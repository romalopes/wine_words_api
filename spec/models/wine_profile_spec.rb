require 'rails_helper'

# Model specs for the `generate_slug` callback on WineProfile.
#
# WineProfile is the canonical wine catalogue that the React finder
# reads. Its public-API `id` is the slug, so the callback has to be
# deterministic and collision-safe.
RSpec.describe WineProfile, type: :model do
  describe "#generate_slug callback" do
    context "when the name is blank" do
      it "leaves the slug nil" do
        profile = described_class.new(name: "", color: "Red")
        profile.valid?
        expect(profile.slug).to be_nil
      end
    end

    context "when the name is provided and the slug is blank" do
      it "parameterizes the name into the slug" do
        profile = described_class.create!(
          name: "Pinot Noir",
          color: "Red",
          notes: '["cherry"]',
          serving: "x",
        )
        expect(profile.slug).to eq("pinot-noir")
      end

      it "strips punctuation and downcases" do
        profile = described_class.create!(
          name: "Müller-Thurgau!",
          color: "White",
          notes: "[]",
          serving: "x",
        )
        expect(profile.slug).to eq("muller-thurgau")
      end
    end

    context "when the caller has already set a slug" do
      it "does not overwrite the explicit slug" do
        profile = described_class.create!(
          slug: "my-pinot",
          name: "Pinot Noir",
          color: "Red",
          notes: "[]",
          serving: "x",
        )
        expect(profile.slug).to eq("my-pinot")
      end
    end

    context "when the desired slug is already taken" do
      it "appends a numeric suffix" do
        described_class.create!(slug: "taken", name: "First", color: "Red", notes: "[]", serving: "x")
        second = described_class.create!(name: "Taken", color: "Red", notes: "[]", serving: "x")
        expect(second.slug).to eq("taken-2")
      end

      it "increments the suffix past existing -2, -3, -4..." do
        described_class.create!(slug: "full", name: "A", color: "Red", notes: "[]", serving: "x")
        described_class.create!(slug: "full-2", name: "B", color: "Red", notes: "[]", serving: "x")
        described_class.create!(slug: "full-3", name: "C", color: "Red", notes: "[]", serving: "x")
        fourth = described_class.create!(name: "Full", color: "Red", notes: "[]", serving: "x")
        expect(fourth.slug).to eq("full-4")
      end

      it "does not collide with the same record being updated" do
        profile = described_class.create!(name: "Identity", color: "Red", notes: "[]", serving: "x")
        expect(profile.slug).to eq("identity")
        profile.update!(serving: "updated serving")
        expect(profile.reload.slug).to eq("identity")
      end
    end

    context "when updating" do
      it "does not regenerate the slug when the name changes" do
        profile = described_class.create!(name: "Original", color: "Red", notes: "[]", serving: "x")
        original_slug = profile.slug
        profile.update!(name: "Renamed")
        expect(profile.reload.slug).to eq(original_slug)
      end
    end
  end
end
