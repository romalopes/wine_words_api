require "rails_helper"

RSpec.describe BillingEvent, type: :model do
  before { Billing::Providers::Stripe }

  it "marks an event processed and is idempotent" do
    event = described_class.claim(
      provider: "stripe",
      provider_event_id: "evt_123",
      event_type: "invoice.paid",
      payload: { foo: "bar" }
    )
    expect(event).to be_persisted
    expect(event.processed_at).to be_present

    # Second claim returns nil (already processed)
    expect(
      described_class.claim(provider: "stripe", provider_event_id: "evt_123", event_type: "invoice.paid")
    ).to be_nil
    expect(described_class.count).to eq(1)
  end

  it "enforces uniqueness of provider+event id" do
    described_class.create!(provider: "stripe", provider_event_id: "evt_1", event_type: "x")
    duplicate = described_class.new(provider: "stripe", provider_event_id: "evt_1", event_type: "x")
    expect(duplicate).not_to be_valid
  end
end
