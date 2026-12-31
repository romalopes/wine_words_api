require "rails_helper"
require "devise"
require "jwt"

# Request specs for Api::V1::HealthController — the public liveness check and
# the admin-gated detailed diagnostic endpoint.
RSpec.describe "Api::V1::Health", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:admin) do
    User.create!(first_name: "Admin", email: "admin@example.com", password: "password123")
  end

  before do
    admin.roles << Role.find_or_create_by!(name: "Admin")
  end

  describe "GET /api/v1/health" do
    it "is public (no auth required) and returns ok" do
      get "/api/v1/health"
      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)
      expect(body["status"]).to eq("ok")
      expect(body["database"]).to eq("ok")
      expect(body["version"]).to eq(AppVersion::VERSION)
      expect(body["sentry"]).to eq({ "initialized" => false }) # assuming no DSN in test
    end

    it "reports the session TTL the backend signs into every JWT" do
      get "/api/v1/health"
      body = JSON.parse(response.body)

      # The effective configured value — the same number warden-jwt_auth bakes
      # into `exp` — not a recomputation, so a misconfigured boot is visible.
      expect(body["session_ttl_seconds"]).to eq(Warden::JWTAuth.config.expiration_time)
      # A seconds-scale value is the days/seconds mix-up: tokens die almost
      # immediately and every authenticated call answers "Signature has
      # expired". The SPA's ApiHealth page turns this row red below 1 hour.
      expect(body["session_ttl_seconds"]).to be >= 1.hour.to_i
    end

    it "includes the application version" do
      get "/api/v1/health"
      body = JSON.parse(response.body)
      expect(body["version"]).to eq(AppVersion::VERSION)
      expect(body["version"]).to be_a(String)
    end

    it "does not leak environment or stack details" do
      get "/api/v1/health"
      body = JSON.parse(response.body)
      expect(body.keys).to contain_exactly("status", "database", "version", "session_ttl_seconds", "sentry")
    end

    it "returns 503 when the database connection fails" do
      allow(ActiveRecord::Base).to receive(:connection_pool).and_raise(ActiveRecord::ConnectionNotEstablished)
      get "/api/v1/health"
      expect(response).to have_http_status(:service_unavailable)
      body = JSON.parse(response.body)
      expect(body["status"]).to eq("error")
      expect(body["database"]).to eq("error")
      expect(body["version"]).to eq(AppVersion::VERSION)
      expect(body["sentry"]).to eq({ "initialized" => false })
    end
  end

  describe "GET /api/v1/health/detailed" do
    it "requires admin authentication" do
      get "/api/v1/health/detailed"
      expect(response).to have_http_status(:unauthorized)
    end

    it "rejects a non-admin authenticated user" do
      user = User.create!(first_name: "Guest", email: "guest@example.com", password: "password123")
      sign_in user
      get "/api/v1/health/detailed"
      expect(response).to have_http_status(:forbidden)
    end

    # Regression coverage for the path the React SPA actually uses. The specs
    # above authenticate through the cookie/session flow (which Warden can
    # resolve directly), so they never exercised the Bearer-JWT strategy.
    # When `authenticate_user!` was skipped for `detailed`, the JWT was never
    # validated, `warden.user(:user)` stayed nil and the endpoint 401'd even
    # for a valid admin token.
    describe "Bearer-JWT authentication (the path the React SPA uses)" do
      def bearer_for(user, impersonated_user_id: nil)
        now = Time.current.to_i
        payload = user.jwt_payload.merge(
          "sub" => user.id,
          "scp" => "user",
          "iat" => now,
          "exp" => now + 1.hour.to_i,
          "jti" => SecureRandom.uuid
        )
        payload["impersonated_user_id"] = impersonated_user_id if impersonated_user_id
        secret = Devise::JWT.config.secret.presence || Rails.application.secret_key_base
        algorithm = Devise::JWT.config.algorithm || "HS256"
        "Bearer #{JWT.encode(payload, secret, algorithm)}"
      end

      it "returns 200 for an admin token (not 401)" do
        get "/api/v1/health/detailed", headers: { "Authorization" => bearer_for(admin) }
        expect(response).to have_http_status(:ok)
        expect(JSON.parse(response.body)["version"]).to eq(AppVersion::VERSION)
      end

      it "returns 401 without a token" do
        get "/api/v1/health/detailed"
        expect(response).to have_http_status(:unauthorized)
      end

      it "returns 403 for a non-admin token" do
        guest = User.create!(first_name: "Guest2", email: "guest2@example.com", password: "password123")
        get "/api/v1/health/detailed", headers: { "Authorization" => bearer_for(guest) }
        expect(response).to have_http_status(:forbidden)
      end

      it "keeps access for an admin who is impersonating a normal user" do
        guest = User.create!(first_name: "Guest3", email: "guest3@example.com", password: "password123")
        get "/api/v1/health/detailed",
            headers: { "Authorization" => bearer_for(admin, impersonated_user_id: guest.id) }
        expect(response).to have_http_status(:ok)
      end
    end

    context "when signed in as an admin" do
      before { sign_in admin }

      it "returns the detailed payload" do
        get "/api/v1/health/detailed"
        expect(response).to have_http_status(:ok)
        body = JSON.parse(response.body)
        expect(body["status"]).to eq("ok")
        expect(body["service"]).to eq("wine-api")
        expect(body["database"]).to eq("ok")
        expect(body["environment"]).to eq(Rails.env)
        expect(body["version"]).to eq(AppVersion::VERSION)
        expect(body["timestamp"]).to be_present
      end

      it "returns the detailed payload with database_details, server, and endpoint sections" do
        get "/api/v1/health/detailed"
        expect(response).to have_http_status(:ok)
        body = JSON.parse(response.body)

        # database_details is shaped per db_connection_info in the controller.
        db = body["database_details"]
        expect(db).to be_a(Hash)
        expect(db.keys).to include(
          "adapter", "database", "host", "port", "username",
          "encoding", "pool", "checkout_timeout",
          "reaping_frequency", "idle_timeout"
        )
        expect(db["adapter"]).to be_a(String)
        expect(db["adapter"]).not_to be_empty
        # Postgres is configured in config/database.yml, so this should hold
        # in dev, test, and production (the spec harness uses Postgres too).
        expect(db["adapter"].downcase).to include("postgres")
        expect(db["pool"]).to be_a(Integer).and(be >= 1)

        # server section.
        server = body["server"]
        expect(server).to be_a(Hash)
        expect(server["rails_version"]).to be_a(String)
        expect(server["ruby"]).to be_a(String)
        expect(server["pid"]).to be_a(Integer)
        expect(server.keys).to include("rails_version", "ruby", "puma_workers",
                                       "hostname", "pid", "render")
        expect(server["render"]).to be_in([ true, false ])

        # endpoint section reflects the actual request.
        endpoint = body["endpoint"]
        expect(endpoint).to be_a(Hash)
        expect(endpoint["scheme"]).to eq("http")
        expect(endpoint["host"]).to be_a(String)
        expect(endpoint["port"]).to be_a(Integer)
        expect(endpoint["base_url"]).to start_with("http://")
        expect(endpoint["path"]).to eq("/api/v1/health/detailed")
      end

      it "reports where uploaded files are stored via storage_details" do
        get "/api/v1/health/detailed"
        expect(response).to have_http_status(:ok)
        body = JSON.parse(response.body)

        storage = body["storage_details"]
        expect(storage).to be_a(Hash)
        expect(storage.keys).to contain_exactly(
          "service", "service_class", "bucket", "region",
          "endpoint", "root", "public"
        )
        # Both S3-family and Disk services expose the symbolic `name` from
        # storage.yml, so this must always be a non-empty string.
        expect(storage["service"]).to be_a(String)
        expect(storage["service"]).not_to be_empty
        expect(storage["service_class"]).to start_with("ActiveStorage::Service::")

        # The remaining fields depend on the configured backend. The test
        # environment uses DiskService (config/environments/test.rb), while
        # dev/prod use the Supabase S3 service — assert whichever shape we get.
        if storage["service_class"].end_with?("DiskService")
          expect(storage["root"]).to be_a(String)
          expect(storage["root"]).not_to be_empty
        elsif storage["service_class"].end_with?("S3Service")
          expect(storage["bucket"]).to be_a(String)
          expect(storage["bucket"]).not_to be_empty
        end

        # The bucket name / root path identifies *where* files live — that is
        # the whole point of this section — so at least one must be present.
        expect([ storage["bucket"], storage["root"] ].compact).not_to be_empty
      end

      it "reports an error status when the database is down" do
        # The admin is signed in via the real DB, so the outage must be
        # simulated at the controller's health check, not at the connection.
        # rubocop:disable RSpec/AnyInstance -- stubbing the controller's own health probe; a connection-level stub would break admin auth
        allow_any_instance_of(Api::V1::HealthController).to receive(:database_connected?).and_return(false)
        # rubocop:enable RSpec/AnyInstance
        get "/api/v1/health/detailed"
        expect(response).to have_http_status(:service_unavailable)
        body = JSON.parse(response.body)
        expect(body["status"]).to eq("error")
        expect(body["database"]).to eq("error")
      end

      it "still serializes the new sections with nil db details when the database is down" do
        # Connection details should fail safely (returning a hash of nils) so
        # admins can still see server/endpoint info even when the DB is gone.
        # The headline status flips to 503 (DB is the headline check), but the
        # body should still serialize the new sections without 500ing.
        # rubocop:disable RSpec/AnyInstance -- stubbing the controller's own health probe; a connection-level stub would break admin auth
        allow_any_instance_of(Api::V1::HealthController).to receive(:database_connected?).and_return(false)
        # rubocop:enable RSpec/AnyInstance
        allow(ActiveRecord::Base).to receive(:connection_db_config).and_raise(StandardError, "boom")
        get "/api/v1/health/detailed"
        expect(response).to have_http_status(:service_unavailable)
        body = JSON.parse(response.body)
        expect(body["database_details"]).to be_a(Hash)
        expect(body["database_details"]["adapter"]).to be_nil
        expect(body["server"]).to be_a(Hash)
        expect(body["endpoint"]).to be_a(Hash)
      end
    end
  end

  # The check that would have caught the empty search index: every other
  # endpoint answered 200 while `?query=` returned nothing, because a NULL
  # tsvector matches nothing and nothing counted how many rows had one.
  describe "GET /api/v1/health/search_index" do
    let(:writer) do
      User.create!(first_name: "Writer", email: "writer@example.com", password: "password123")
    end

    def create_article(title)
      Article.create!(title: title, body: "A wet January.", status: "published", user: writer)
    end

    def search_index_as_admin
      sign_in admin
      get "/api/v1/health/search_index"
      JSON.parse(response.body)
    end

    it "is admin-only, like the other diagnostics" do
      get "/api/v1/health/search_index"
      expect(response).to have_http_status(:unauthorized)
    end

    it "reports ok while every row has a vector" do
      create_article("Harvest notes")

      body = search_index_as_admin

      expect(response).to have_http_status(:ok)
      expect(body["status"]).to eq("ok")
      expect(body["articles"]).to eq("total" => 1, "indexed" => 1, "missing" => 0)
      expect(body["reviews"]).to eq("total" => 0, "indexed" => 0, "missing" => 0)
    end

    it "reports degraded with the repair command when rows were never indexed" do
      # The state the shipped migration left the database in: the column arrived
      # after the rows, so it was empty for all of them.
      create_article("Harvest notes")
      Article.update_all(searchable: nil)

      body = search_index_as_admin

      expect(body["status"]).to eq("degraded")
      expect(body["articles"]).to eq("total" => 1, "indexed" => 0, "missing" => 1)
      expect(body["reindex_command"]).to eq("bin/rails search:reindex")
      expect(body["generated_at"]).to be_present
    end

    # 200 even when degraded, on purpose: the health runner marks a check failed
    # from its validator, and a 5xx here would read as an outage rather than as
    # an index that needs rebuilding.
    it "still answers 200 when the index is degraded" do
      create_article("Harvest notes")
      Article.update_all(searchable: nil)

      search_index_as_admin

      expect(response).to have_http_status(:ok)
    end
  end

  describe "GET /api/v1/health/processes" do
    it "is admin-only, like the other diagnostics" do
      get "/api/v1/health/processes"
      expect(response).to have_http_status(:unauthorized)
    end

    it "rejects a non-admin authenticated user" do
      user = User.create!(first_name: "Guest Procs", email: "guest-processes@example.com",
                          password: "password123")
      sign_in user
      get "/api/v1/health/processes"
      expect(response).to have_http_status(:forbidden)
    end

    it "reports the current process and its GC counters for an admin" do
      sign_in admin
      get "/api/v1/health/processes"

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)
      expect(body["current"]["pid"]).to eq(Process.pid)
      expect(body["current"]["gc"]["heap_live_slots"]).to be_a(Integer)
      expect(body["processes"]).to be_an(Array)
      expect(body["totals"]["process_count"]).to eq(body["processes"].size)
      expect(body["generated_at"]).to be_present
    end

    it "never exposes command lines or credentials" do
      sign_in admin
      get "/api/v1/health/processes"

      expect(response.body).not_to include("cmdline")
      expect(response.body).not_to include("PATH")
      if ENV["DATABASE_URL"].present?
        expect(response.body).not_to include(ENV["DATABASE_URL"])
      end
    end
  end
end
