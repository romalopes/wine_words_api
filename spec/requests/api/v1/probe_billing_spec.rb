require "rails_helper"
require "devise"

RSpec.describe "PROBE billing signed-in", type: :request do
  include Devise::Test::IntegrationHelpers

  it "lets an admin view the billing summary of an editorial-pending package" do
    admin = User.create!(first_name: "ProbeAdmin", email: "probe-admin@example.com", password: "password123")
    admin.roles << Role.find_or_create_by!(name: "Admin")
    pkg = WinePackage.create!(
      source: "trade_submission",
      status: "editorial_pending",
      contact_snapshot: { "contact_name" => "Probe", "email" => "probe@example.com" },
      wine_package_items_attributes: [
        { proposed_wine_name: "Probe Wine", proposed_vintage_year: 2023, quantity: 2 }
      ]
    )
    sign_in admin
    get "/api/v1/wine_packages/#{pkg.id}/billing"
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to have_key("payment_state")
  end
end
