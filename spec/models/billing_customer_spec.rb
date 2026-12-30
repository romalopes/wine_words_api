require "rails_helper"

RSpec.describe BillingCustomer, type: :model do
  let(:user) { User.create!(first_name: "Roma", email: "billing-customer@example.com", password: "password123") }

  # Ensure the Stripe provider is registered before validation runs (autoloading
  # is lazy in tests, and provider inclusion is validated against the registry).
  before { Billing::Providers::Stripe }

  it "is valid with a user, provider and provider customer id" do
    customer = described_class.create!(
      user: user,
      provider: "stripe",
      provider_customer_id: "cus_123"
    )
    expect(customer).to be_persisted
  end

  it "enforces a unique provider customer id per provider" do
    described_class.create!(user: user, provider: "stripe", provider_customer_id: "cus_123")
    duplicate = described_class.new(
      user: User.create!(first_name: "Other", email: "other@example.com", password: "password123"),
      provider: "stripe",
      provider_customer_id: "cus_123"
    )
    expect(duplicate).not_to be_valid
  end

  it "enforces one provider per user" do
    described_class.create!(user: user, provider: "stripe", provider_customer_id: "cus_123")
    duplicate = described_class.new(user: user, provider: "stripe", provider_customer_id: "cus_456")
    expect(duplicate).not_to be_valid
  end
end
