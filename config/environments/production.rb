require "active_support/core_ext/integer/time"

Rails.application.configure do
  # Settings specified here will take precedence over those in config/application.rb.

  # Code is not reloaded between requests.
  config.enable_reloading = false

  # Eager load code on boot for better performance and memory savings (ignored by Rake tasks).
  config.eager_load = true

  # Full error reports are disabled.
  config.consider_all_requests_local = false

  # Store uploaded files on the local file system (see config/storage.yml for options).
  # config.active_storage.service = :local
  config.active_storage.service = :cloudflare_r2

  # --- Host authorization ---------------------------------------------------
  # ActionDispatch::HostAuthorization rejects any request whose Host header is
  # not listed in config.hosts. In production it returns a bare 403 and logs
  # "Blocked hosts: <host>". That looks like a CORS failure but is not one:
  # Rack::Cors is inserted at the top of the stack, so it still answers OPTIONS
  # preflights with the correct Access-Control-* headers while the real GET is
  # rejected here.
  #
  # Render routes by hostname, so every hostname that can reach this service
  # must be listed. Three sources are combined:
  #
  #   1. RENDER_EXTERNAL_HOSTNAME - injected automatically by Render for the
  #      service's current public hostname, so renaming a service cannot
  #      silently start 403-ing every request.
  #   2. ALLOWED_HOSTS - comma or whitespace separated extras: custom domains
  #      and any legacy *.onrender.com alias Render still routes here (for
  #      example wine-prediction-api-mq4a.onrender.com). Legacy aliases are NOT
  #      covered by RENDER_EXTERNAL_HOSTNAME and must be listed explicitly.
  #   3. APP_HOST - the canonical hostname already used for mailer URLs.
  #
  # See docs/LOCAL_AND_DEPLOYMENT_SETUP.md for the deployment checklist.
  render_external_hostname = ENV["RENDER_EXTERNAL_HOSTNAME"].presence
  config.hosts << render_external_hostname if render_external_hostname

  app_host = ENV["APP_HOST"].presence
  config.hosts << app_host if app_host

  allowed_hosts = ENV.fetch("ALLOWED_HOSTS", "").split(/[,\s]+/).map(&:strip).reject(&:empty?)
  allowed_hosts.each { |host| config.hosts << host }

  # Allow local testing in production mode
  if ENV["ALLOW_LOCALHOST_IN_PRODUCTION"] == "true"
    config.hosts << "localhost"
    config.hosts << "127.0.0.1"
  end

  # Cache assets for far-future expiry since they are all digest stamped.
  config.public_file_server.headers = { "cache-control" => "public, max-age=#{1.year.to_i}" }

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  # config.asset_host = "http://assets.example.com"


  # Assume all access to the app is happening through a SSL-terminating reverse proxy.
  # config.assume_ssl = true

  # Force all access to the app over SSL, use Strict-Transport-Security, and use
  # secure cookies as defined below, unless DISABLE_FORCE_SSL is set.
  # The deployed app sits behind a TLS-terminating proxy (Render's edge, with
  # Thruster in front of Puma inside the container), which forwards
  # X-Forwarded-Proto: https, so this is a no-op there.
  #
  # Running `rails server -e production` locally has NO TLS terminator: this
  # redirects every request to https://localhost:3000, and the browser then
  # speaks TLS to plain Puma - Puma logs "Invalid HTTP format ... Are you
  # trying to open an SSL connection to a non-SSL Puma?", while browsers show
  # ERR_SSL_PROTOCOL_ERROR. It also pins an HSTS entry for `localhost` in the
  # browser (Rails defaults HSTS to 2 years), which keeps upgrading localhost
  # requests to HTTPS even after this is disabled - clear it at
  # chrome://net-internals/#hsts ("Delete domain security policies").
  #
  # Opt out for local runs with DISABLE_FORCE_SSL=true. Render never sets that
  # variable, so the deployed service keeps forcing SSL.
  config.force_ssl = ENV["DISABLE_FORCE_SSL"] != "true"

  # Skip http-to-https redirect for the default health check endpoint.
  # config.ssl_options = { redirect: { exclude: ->(request) { request.path == "/up" } } }
  # Skip it for /up as well: Render's health check must get an immediate 200
  # from healthCheckPath regardless of scheme, never a 301 redirect.
  config.ssl_options = { redirect: { exclude: ->(req) { req.host =~ /\Alocalhost\z|127\.0\.0\.1|\[::1\]/ || req.path == "/up" } } }

  # Log to STDOUT with the current request id as a default log tag.
  # config.logger = ActiveSupport::Logger.new("log/production.log")
  config.log_tags = [ :request_id ]
  config.logger   = ActiveSupport::TaggedLogging.logger(STDOUT)

  # Change to "debug" to log everything (including potentially personally-identifiable information!).
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "debug")

  # Prevent health checks from clogging up the logs.
  config.silence_healthcheck_path = "/up"

  # Don't log any deprecations.
  config.active_support.report_deprecations = false

  # Replace the default in-process memory cache store with a durable alternative.
  config.cache_store = :solid_cache_store

  # Replace the default in-process and non-durable queuing backend for Active Job.
  config.active_job.queue_adapter = :solid_queue
  # Solid Queue shares the primary database connection on Render. If you
  # ever add a separate `queue:` sub-connection to config/database.yml,
  # change this to: config.solid_queue.connects_to = { database: { writing: :queue } }

  # Ignore bad email addresses and do not raise email delivery errors.
  # Set this to true and configure the email server for immediate delivery to raise delivery errors.
  # config.action_mailer.raise_delivery_errors = false
  config.action_mailer.perform_deliveries = true
  config.action_mailer.raise_delivery_errors = true

  # Set host to be used by links generated in mailer templates.
  config.action_mailer.default_url_options = {
    host: ENV.fetch("APP_HOST", "example.com")
  }
    config.action_mailer.smtp_settings = {
    address: ENV.fetch("SMTP_ADDRESS", "localhost"),
    port: ENV.fetch("SMTP_PORT", 587).to_i,
    domain: ENV.fetch("SMTP_DOMAIN", "localhost"),
    user_name: ENV.fetch("SMTP_USERNAME", ""),
    password: ENV.fetch("SMTP_PASSWORD", ""),
    authentication: ENV.fetch("SMTP_AUTHENTICATION", "plain").to_sym,
    enable_starttls_auto: ENV.fetch("SMTP_ENABLE_STARTTLS", "true") == "true",
    open_timeout: 5,
    read_timeout: 5,
    return_path: ENV.fetch("MAIL_FROM", "from@example.com")
    }

  # Trust proxy headers for accurate client IP detection behind load balancers/proxies
  # Configure based on your deployment platform (Render, AWS, etc.)
  config.action_dispatch.trusted_proxies = [ "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16" ] # RFC 1918 private networks
  config.action_dispatch.ip_spoofing_check = true

  #   /.*\.example\.com/ # Allow requests from subdomains like `www.example.com`
  # ]
  #
  # Skip DNS rebinding protection for the default health check endpoint.
  # config.host_authorization = { exclude: ->(request) { request.path == "/up" } }
end
