# The session JWT lifetime is part of the client contract, not an
# implementation detail.
#
# `jwt.expiration_time` in devise-jwt / warden-jwt_auth is in SECONDS
# (TokenEncoder builds the claim as `exp = iat + expiration_time`, its own
# default being 3600), while config/initializers/devise.rb reads
# API_SESSION_TTL_DAYS. Passing the day count straight through minted tokens
# that lived for 7 *seconds*: a few seconds after signing in, every
# authenticated call — GET /api/v1/health/detailed, /me, … — answered
# 401 {"error":"Signature has expired"} (JWT::ExpiredSignature raised by the
# devise-jwt Warden strategy, rendered by Devise::FailureApp).
#
# Every other spec hand-crafts its bearer token with `exp = now + 1.hour`, so
# nothing ever exercised the TTL the API actually issues. These specs do.
require "rails_helper"
require "jwt"

RSpec.describe "Session JWT lifetime", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  before do
    # Side-effect setup: user creation assigns the default free plan.
    Subscription.find_by(slug: "free") ||
      Subscription.create!(name: "FREE", slug: "free", yearly_price_cents: 0,
                           monthly_price_cents: 0, currency: "AUD", is_default: true,
                           visible: true, active: true)
  end

  let(:user) do
    User.create!(first_name: "Ttl Person", email: "session-ttl@example.com",
                 password: "password123")
  end

  # The lifetime the initializer derives: API_SESSION_TTL_DAYS days, in seconds.
  def expected_ttl
    ENV.fetch("API_SESSION_TTL_DAYS", 7).to_i.days.to_i
  end

  def jwt_secret
    Devise::JWT.config.secret.presence || Rails.application.secret_key_base
  end

  def jwt_algorithm
    Devise::JWT.config.algorithm || "HS256"
  end

  # Signs in through the real endpoint and returns the bearer token
  # devise-jwt put on the response — the exact string the React SPA persists
  # in localStorage and replays as `Authorization: Bearer <token>`.
  def signed_in_token
    post "/api/v1/auth/sign_in",
         params: { user: { email: user.email, password: "password123" } },
         as: :json
    expect(response).to have_http_status(:ok)
    header = response.headers["Authorization"]
    expect(header).to be_present
    header.split(" ").last
  end

  # A bearer token built by the *same* encoder devise-jwt runs at sign-in
  # (Warden::JWTAuth::Hooks#add_token_to_env → UserEncoder), so `exp` comes
  # from the configured expiration_time. Used for the follow-up requests so the
  # Warden session cookie that POST /auth/sign_in also sets cannot authenticate
  # the request on its own — the point is to exercise the Bearer path the SPA
  # relies on.
  def bearer_token_for(user)
    token, = Warden::JWTAuth::UserEncoder.new.call(user, :user, nil)
    "Bearer #{token}"
  end

  def decode(token)
    JWT.decode(token, jwt_secret, true, algorithm: jwt_algorithm).first
  end

  describe "the configured expiration_time" do
    it "is expressed in seconds (the warden-jwt_auth contract), not in days" do
      expect(Warden::JWTAuth.config.expiration_time).to eq(expected_ttl)
    end

    it "is long enough to survive more than a few seconds" do
      expect(Warden::JWTAuth.config.expiration_time).to be >= 1.hour.to_i
    end
  end

  describe "POST /api/v1/auth/sign_in" do
    it "issues a token whose exp - iat equals the configured lifetime" do
      payload = decode(signed_in_token)

      expect(payload["exp"] - payload["iat"]).to eq(expected_ttl)
    end

    it "still accepts that session 10 seconds later (the regression)" do
      # With the days/seconds mix-up the `exp` was 7 seconds out, so the token
      # was already expired before the SPA could replay it.
      user.roles << Role.find_or_create_by!(name: "Admin")
      bearer = bearer_token_for(user)

      travel 10.seconds do
        get "/api/v1/health/detailed", headers: { "Authorization" => bearer }, as: :json

        expect(response).to have_http_status(:ok)
      end
    end

    it "rejects the session once the configured lifetime has elapsed" do
      user.roles << Role.find_or_create_by!(name: "Admin")
      bearer = bearer_token_for(user)

      travel (expected_ttl + 10).seconds do
        get "/api/v1/health/detailed", headers: { "Authorization" => bearer }, as: :json

        expect(response).to have_http_status(:unauthorized)
        expect(JSON.parse(response.body)["error"]).to eq("Signature has expired")
      end
    end
  end

  describe "an expired bearer token" do
    # Documents the wire contract the SPA's ApiHealth panel surfaces verbatim in
    # its Response Payload box.
    def expired_token_for(user)
      now = Time.current.to_i
      payload = user.jwt_payload.merge(
        "sub" => user.id,
        "scp" => "user",
        "iat" => now - 2.hours.to_i,
        "exp" => now - 1.hour.to_i,
        "jti" => SecureRandom.uuid
      )
      JWT.encode(payload, jwt_secret, jwt_algorithm)
    end

    it "is answered with 401 and the JWT gem's message (not a test-access error)" do
      get "/api/v1/health/detailed",
          headers: { "Authorization" => "Bearer #{expired_token_for(user)}" }, as: :json

      expect(response).to have_http_status(:unauthorized)
      body = JSON.parse(response.body)
      expect(body["error"]).to eq("Signature has expired")
      expect(body["code"]).to be_nil
    end
  end
end
