require "rails_helper"
require "stringio"

# Issue #221, phase 5: the per-request memory line, driven through the real Rack
# interface (`Rack::MockRequest.env_for`) rather than by calling private helpers,
# so the examples prove what a real request does: the response is returned
# unchanged, the line carries the before/after counters, and a failing app or a
# failing logger never changes the outcome of the request.
#
# The middleware is registered only outside the test suite (see
# config/initializers/request_memory_monitoring.rb) — the examples build it with
# an explicit config instead of relying on the environment.
RSpec.describe Diagnostics::RequestInstrumentation do
  let(:log) { StringIO.new }
  let(:logger) { Logger.new(log) }
  let(:rack_app) { ->(_env) { [ 200, { "content-type" => "application/json" }, [ "{}" ] ] } }
  let(:config) { request_config }

  def request_config(rate: 1.0, slow_ms: 1000, enabled: true)
    Diagnostics::MemoryMonitoring::RequestConfig.new(rate: rate, slow_ms: slow_ms, enabled: enabled)
  end

  def build_middleware(rack_app: self.rack_app, config: self.config)
    described_class.new(rack_app, logger: logger, config: config)
  end

  def env_for(path = "/api/v1/reviews", **options)
    Rack::MockRequest.env_for(path, method: "GET", **options)
  end

  def last_payload
    JSON.parse(log.string.lines.last[/\{.*\}/])
  end

  it "writes one request_memory line with the before and after counters" do
    status, _headers, body = build_middleware.call(env_for)

    expect(status).to eq(200)
    expect(body).to eq([ "{}" ])
    payload = last_payload
    expect(payload).to include(
      "event" => "request_memory",
      "pid" => Process.pid,
      "method" => "GET",
      "path" => "/api/v1/reviews",
      "status" => 200,
      "success" => true,
      "error_class" => nil
    )
    expect(payload["duration_ms"]).to be_a(Numeric)
    expect(payload["rss_mb_before"]).to be_a(Numeric)
    expect(payload["rss_mb_after"]).to be_a(Numeric)
    expect(payload["heap_live_slots_before"]).to be_a(Integer)
    expect(payload["heap_live_slots_after"]).to be_a(Integer)
    expect(payload["gc_count_before"]).to be_a(Integer)
    expect(payload["gc_count_after"]).to be_a(Integer)
    expect(payload["threads"]).to be_a(Integer)
  end

  it "records the Rails request id" do
    env = env_for
    env["action_dispatch.request_id"] = "abc-123"

    build_middleware.call(env)

    expect(last_payload).to include("request_id" => "abc-123")
  end

  # The fast path: no /proc read and no GC.stat when monitoring is off, so the
  # middleware costs nothing on a service that has it disabled.
  it "is a pass-through that reads nothing when monitoring is off" do
    allow(Diagnostics::Memory).to receive(:rss_kb)

    status, _headers, body = build_middleware(config: request_config(enabled: false)).call(env_for)

    expect([ status, body ]).to eq([ 200, [ "{}" ] ])
    expect(log.string).to be_empty
    expect(Diagnostics::Memory).not_to have_received(:rss_kb)
  end

  it "writes nothing for a fast successful request that was not sampled" do
    status = build_middleware(config: request_config(rate: 0.0)).call(env_for).first

    expect(status).to eq(200)
    expect(log.string).to be_empty
  end

  it "always logs a request from the slow threshold on, even with a zero rate" do
    build_middleware(config: request_config(rate: 0.0, slow_ms: 0)).call(env_for)

    expect(last_payload).to include("event" => "request_memory")
  end

  it "always logs a server error, even with a zero rate" do
    failing = ->(_env) { [ 503, {}, [ "unavailable" ] ] }

    build_middleware(rack_app: failing, config: request_config(rate: 0.0, slow_ms: 60_000)).call(env_for)

    expect(last_payload).to include("status" => 503)
  end

  it "re-raises an exception untouched and still records the failure" do
    raising = ->(_env) { raise ArgumentError, "probe failure" }

    expect { build_middleware(rack_app: raising).call(env_for) }.to raise_error(ArgumentError, "probe failure")

    expect(last_payload).to include("success" => false, "error_class" => "ArgumentError", "status" => nil)
    expect(log.string).not_to include("probe failure")
  end

  it "still returns the response when the logger raises" do
    allow(logger).to receive(:info).and_raise(IOError, "closed stream")

    status, _headers, body = build_middleware.call(env_for)

    expect([ status, body ]).to eq([ 200, [ "{}" ] ])
  end

  it "never logs the query string, headers or body" do
    secret = "super-secret-token"
    env = env_for("/api/v1/reviews?email=user%40example.com&token=#{secret}",
                  method: "POST",
                  "HTTP_AUTHORIZATION" => "Bearer #{secret}",
                  input: "password=#{secret}")

    build_middleware.call(env)

    expect(log.string).to include("request_memory")
    expect(log.string).not_to include(secret)
    expect(log.string).not_to include("user%40example.com", "user@example.com")
  end

  it "skips the health check and the static probes" do
    %w[ /up /assets/application.js /favicon.ico /robots.txt ].each do |path|
      build_middleware.call(env_for(path))
    end

    expect(log.string).to be_empty
  end
end
