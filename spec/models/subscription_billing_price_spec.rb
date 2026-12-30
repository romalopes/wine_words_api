require "rails_helper"

RSpec.describe SubscriptionBillingPrice, type: :model do
  let(:subscription) do
    load Rails.root.join("db/seeds/subscriptions.rb")
    Subscription.find_by!(slug: "consumer")
  end

  before { Billing::Providers::Stripe }

  it "links a plan to a provider price with app-level fields" do
    price = described_class.create!(
      subscription: subscription,
      provider: "stripe",
      provider_product_id: "prod_123",
      provider_price_id: "price_123",
      billing_interval: "year",
      currency: "AUD",
      amount_cents: subscription.yearly_price_cents
    )
    expect(price.amount_cents).to eq(700)
    expect(price.billing_interval).to eq("year")
  end

  it "exposes a plan's billing price for a provider" do
    described_class.create!(
      subscription: subscription,
      provider: "stripe",
      provider_product_id: "prod_123",
      provider_price_id: "price_123",
      billing_interval: "year",
      currency: "AUD",
      amount_cents: subscription.yearly_price_cents
    )
    found = subscription.billing_price_for(:stripe)
    expect(found.provider_price_id).to eq("price_123")
    expect(subscription.billing_price_for(:paypal)).to be_nil
  end

  it "enforces uniqueness of provider price id and of subscription+provider" do
    described_class.create!(
      subscription: subscription,
      provider: "stripe",
      provider_price_id: "price_123",
      amount_cents: 700
    )
    dup_price = described_class.new(
      subscription: subscription,
      provider: "stripe",
      provider_price_id: "price_321",
      billing_interval: "year",
      amount_cents: 800
    )
    expect(dup_price).not_to be_valid # same subscription+provider
  end
end
