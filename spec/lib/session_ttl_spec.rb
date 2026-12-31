# frozen_string_literal: true

# Unit specs for SessionTtl — the parser that turns API_SESSION_TTL_DAYS into
# the SECONDS value warden-jwt_auth's `expiration_time` expects.
#
# The 2026-12-31 production incident was exactly the unit mismatch this class
# exists to guard: a raw day count minted 7-second tokens, so every
# authenticated request a few seconds after sign-in answered 401
# {"error":"Signature has expired"}. The blank/garbage fallback matters because
# `"".to_i` is 0 — an instantly-expiring token that is indistinguishable from
# the bug above.
require "rails_helper"

RSpec.describe SessionTtl do
  describe ".expiration_time" do
    it "converts the configured days into seconds" do
      expect(described_class.expiration_time("7")).to eq(7.days.to_i)
    end

    it "defaults to 7 days" do
      expect(described_class.expiration_time(nil)).to eq(7.days.to_i)
      expect(described_class.expiration_time("")).to eq(7.days.to_i)
      expect(described_class.expiration_time("   ")).to eq(7.days.to_i)
    end

    it "never yields a zero-second token from unparseable input" do
      [ "abc", "7.days", "0x10", "7 days" ].each do |garbage|
        expect(described_class.expiration_time(garbage)).to eq(7.days.to_i)
      end
    end
  end

  describe ".days" do
    it "accepts a clean integer" do
      expect(described_class.days("30")).to eq(30)
    end

    it "falls back to the default for blank and non-numeric values" do
      [ nil, "", "  ", "abc", "7.days" ].each do |raw|
        expect(described_class.days(raw)).to eq(SessionTtl::DEFAULT_DAYS)
      end
    end

    it "warns when a value is present but unparseable" do
      allow(Rails.logger).to receive(:warn)
      described_class.days("fortnight")
      expect(Rails.logger).to have_received(:warn).with(/API_SESSION_TTL_DAYS="fortnight"/)
    end

    it "warns when the value looks like seconds pasted into a days variable" do
      allow(Rails.logger).to receive(:warn)
      described_class.days("604800")
      expect(Rails.logger).to have_received(:warn).with(/604800 is over 365 days/)
    end

    it "does not warn for a sane value" do
      allow(Rails.logger).to receive(:warn)
      described_class.days("30")
      expect(Rails.logger).not_to have_received(:warn)
    end
  end
end
