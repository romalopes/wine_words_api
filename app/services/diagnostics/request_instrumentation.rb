# Per-request memory line (issue #221, phase 5): one JSON line for a sample of
# HTTP requests with the RSS, heap live slots and GC count before and after the
# response, plus method, path, status, duration and process id.
#
# Why: the periodic `process_memory` line (Diagnostics::ProcessSampler) shows
# *that* the Puma container grew between two samples, never *which request* made
# it grow. Rails' own "Completed 200 OK in 12ms … GC: 132ms" line carries the
# status and the duration but no RSS and no heap size, and it is written for
# every request — so this middleware adds the memory numbers, for the requests
# that matter only: a random sample plus everything slow or failed. A typical
# line:
#
#   {"event":"request_memory","ts":"2026-12-31T12:00:00Z","pid":36,"kind":"puma",
#    "request_id":"9f0c…","method":"GET","path":"/api/v1/reviews","route":null,
#    "status":200,"duration_ms":412.6,"success":true,"error_class":null,
#    "rss_mb_before":181.2,"rss_mb_after":196.8,"rss_delta_mb":15.6,
#    "heap_live_slots_before":412000,"heap_live_slots_after":548730,
#    "gc_count_before":31,"gc_count_after":33,"threads":7}
#
# Placement: registered by config/initializers/request_memory_monitoring.rb with
# `middleware.insert_before 0`, so it wraps the whole stack — Rack::Attack's
# 429s, CORS preflight and the force_ssl redirects included, not just the Rails
# app. The request id is read from the env *after* the app returns, so
# ActionDispatch::RequestId has already set it.
#
# Never breaks a request: the app is called outside any rescue (an exception
# propagates untouched and telemetry is written from the `ensure`), and every
# read and every log is rescued. Nothing about the query string, params,
# headers, body or user is ever written — method, path and numbers only.
#
# Cost: one /proc/self/status read and one GC.stat per request (~0.1 ms), and a
# JSON line for roughly MEMORY_MONITORING_REQUEST_RATE of them. When monitoring
# is off the middleware is a pass-through that reads nothing at all.
module Diagnostics
  class RequestInstrumentation
    # Paths that would only add noise: Render's health check (already silenced
    # by config.silence_healthcheck_path) and the static probes.
    EXCLUDED_PREFIXES = %w[ /up /assets /favicon /robots.txt ].freeze

    def initialize(app, logger: Rails.logger, config: Diagnostics::MemoryMonitoring.request_monitoring)
      @app = app
      @logger = logger
      @config = config
    end

    def call(env)
      return @app.call(env) unless instrument?(env)

      before = snapshot
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      status = nil
      error_class = nil

      begin
        status, headers, body = @app.call(env)
      rescue StandardError => e
        # Remember the class for the log line (never the message) and let the
        # exception continue to Rails' own error handling untouched.
        error_class = e.class.name
        raise
      ensure
        log_request(env, before: before, started: started, status: status, error_class: error_class)
      end

      [ status, headers, body ]
    end

    private

    def instrument?(env)
      @config.enabled? && !excluded?(env["PATH_INFO"].to_s)
    end

    def excluded?(path)
      EXCLUDED_PREFIXES.any? { |prefix| path.start_with?(prefix) }
    end

    # One /proc read + one GC.stat: the same primitives (and the same cost) the
    # per-job instrumentation uses.
    def snapshot
      stat = GC.stat
      {
        rss_kb: Diagnostics::Memory.rss_kb,
        heap_live_slots: stat[:heap_live_slots],
        gc_count: stat[:count]
      }
    rescue StandardError
      {}
    end

    # Called from the `ensure`, so it also runs for a request that raised. The
    # whole body is rescued: telemetry must never turn a 200 into a 500, nor
    # replace the exception the app raised.
    def log_request(env, before:, started:, status:, error_class:)
      duration_ms = duration_ms_since(started)
      return unless @config.log?(duration_ms: duration_ms, status: status.to_i, failed: error_class.present?)

      after = snapshot
      @logger.info(payload(env, before, after, duration_ms, status, error_class).to_json)
    rescue StandardError
      nil
    end

    def duration_ms_since(started)
      (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000.0
    end

    def payload(env, before, after, duration_ms, status, error_class)
      rss_before = Diagnostics::Memory.mb(before[:rss_kb])
      rss_after = Diagnostics::Memory.mb(after[:rss_kb])

      {
        event: "request_memory",
        ts: Time.current.utc.iso8601,
        pid: Process.pid,
        kind: Diagnostics::Processes.current_kind,
        request_id: env["action_dispatch.request_id"],
        method: env["REQUEST_METHOD"],
        path: env["PATH_INFO"],
        route: env["action_dispatch.route_uri_pattern"],
        status: status,
        duration_ms: duration_ms.round(1),
        success: error_class.nil?,
        error_class: error_class,
        rss_mb_before: rss_before,
        rss_mb_after: rss_after,
        rss_delta_mb: rss_before && rss_after ? (rss_after - rss_before).round(1) : nil,
        heap_live_slots_before: before[:heap_live_slots],
        heap_live_slots_after: after[:heap_live_slots],
        gc_count_before: before[:gc_count],
        gc_count_after: after[:gc_count],
        threads: Diagnostics::Memory.thread_count
      }
    end
  end
end
