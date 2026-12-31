# Configuration for the free production memory monitoring (issue #222).
#
#   MEMORY_MONITORING_ENABLED         "true"/"1"/"yes"/"on" turns it on; any
#                                     other value — "false", "0", blank —
#                                     turns it off. When unset, the legacy
#                                     RSS_SAMPLER_INTERVAL > 0 keeps it on, so a
#                                     Render dashboard still carrying the
#                                     pre-#222 variable behaves as before.
#   MEMORY_MONITORING_INTERVAL        seconds between samples (default 60, and
#                                     never below MIN_INTERVAL: a typo must not
#                                     turn the sampler into a busy loop).
#   MEMORY_MONITORING_JOB_LOG_MS      a job slower than this writes a job_memory
#                                     line; 0 = every job, "off"/negative = no
#                                     job lines. Unset falls back to
#                                     SLOW_JOB_LOG_MS, then to 0.
#   MEMORY_MONITORING_REQUEST_RATE    share of HTTP requests that write a
#                                     request_memory line (0..1, default 0.05);
#                                     "off" = no request lines at all. Slow
#                                     requests and every 5xx are always written.
#   MEMORY_MONITORING_REQUEST_SLOW_MS from this duration on a request is always
#                                     written (default 1000); 0 = every request,
#                                     "off"/negative = the trigger is off.
#
# Nothing here touches Puma, Solid Queue or the queue configuration — these
# variables only decide what gets logged.
module Diagnostics
  module MemoryMonitoring
    ENABLED_KEY = "MEMORY_MONITORING_ENABLED"
    INTERVAL_KEY = "MEMORY_MONITORING_INTERVAL"
    JOB_LOG_KEY = "MEMORY_MONITORING_JOB_LOG_MS"
    REQUEST_RATE_KEY = "MEMORY_MONITORING_REQUEST_RATE"
    REQUEST_SLOW_KEY = "MEMORY_MONITORING_REQUEST_SLOW_MS"
    LEGACY_INTERVAL_KEY = "RSS_SAMPLER_INTERVAL"
    LEGACY_JOB_LOG_KEY = "SLOW_JOB_LOG_MS"

    DEFAULT_INTERVAL = 60
    MIN_INTERVAL = 5
    DEFAULT_REQUEST_RATE = 0.05
    DEFAULT_REQUEST_SLOW_MS = 1000
    TRUTHY = %w[true 1 yes on].freeze
    OFF = "off".freeze

    # Immutable settings for Diagnostics::RequestInstrumentation, read once at
    # boot. `rate` is the share of requests written to the log (0..1) and
    # `slow_ms` the duration from which a request is written regardless (nil =
    # that trigger is off). Every 5xx and every failed request is written even
    # when the rate is 0 — that is what makes a small sample safe: the requests
    # that actually matter are never dropped.
    class RequestConfig
      attr_reader :rate, :slow_ms

      def initialize(rate: 0.0, slow_ms: nil, enabled: false)
        @rate = rate
        @slow_ms = slow_ms
        @enabled = enabled
      end

      def enabled?
        @enabled
      end

      def log?(duration_ms:, status:, failed: false)
        return true if failed || status.to_i >= 500
        return true if @slow_ms && duration_ms >= @slow_ms
        return false unless @rate.positive?

        Random.rand < @rate
      end
    end

    module_function

    def enabled?(env = ENV)
      raw = env[ENABLED_KEY].to_s.strip
      return TRUTHY.include?(raw.downcase) if raw.present?

      legacy_interval(env).positive?
    end

    def interval(env = ENV)
      raw = env[INTERVAL_KEY].to_s.strip
      seconds = raw.present? ? raw.to_i : legacy_interval(env)
      seconds = DEFAULT_INTERVAL if seconds <= 0

      [ seconds, MIN_INTERVAL ].max
    end

    # 0 = log every job, > 0 = only jobs slower than that, negative = no job
    # lines at all (the sampler can stay on while job instrumentation is off).
    def job_log_threshold_ms(env = ENV)
      raw = env[JOB_LOG_KEY].to_s.strip
      raw = env[LEGACY_JOB_LOG_KEY].to_s.strip if raw.empty?
      return 0 if raw.empty?
      return -1 if raw.casecmp(OFF).zero?

      raw.to_i
    end

    # Whether job instrumentation should do anything at all: monitoring on and
    # the threshold not explicitly off. A pre-#222 dashboard that still sets
    # SLOW_JOB_LOG_MS (and nothing else) keeps its slow-job lines; an explicit
    # MEMORY_MONITORING_ENABLED=false always wins.
    def job_monitoring?(env = ENV)
      return false if job_log_threshold_ms(env).negative?
      return true if legacy_job_log?(env) && env[ENABLED_KEY].to_s.strip.empty?

      enabled?(env)
    end

    def legacy_job_log?(env)
      raw = env[LEGACY_JOB_LOG_KEY].to_s.strip

      raw.present? && raw.to_i.positive?
    end

    def legacy_interval(env)
      env[LEGACY_INTERVAL_KEY].to_i
    end

    # Settings for Diagnostics::RequestInstrumentation. `enabled?` is false when
    # the master switch (MEMORY_MONITORING_ENABLED / the legacy interval) is off
    # or MEMORY_MONITORING_REQUEST_RATE is "off" — in both cases the middleware
    # is a plain pass-through and reads nothing.
    def request_monitoring(env = ENV)
      rate = request_rate(env)

      RequestConfig.new(
        enabled: enabled?(env) && !rate.nil?,
        rate: rate || 0.0,
        slow_ms: request_slow_ms(env)
      )
    end

    # Share of requests that get a request_memory line: 0..1, default
    # DEFAULT_REQUEST_RATE. nil when the variable is "off" (no request lines at
    # all — the periodic process_memory/container_memory lines keep running).
    def request_rate(env = ENV)
      raw = env[REQUEST_RATE_KEY].to_s.strip
      return nil if raw.casecmp(OFF).zero?
      return DEFAULT_REQUEST_RATE if raw.empty?

      value = Float(raw, exception: false)
      value.nil? ? DEFAULT_REQUEST_RATE : value.clamp(0.0, 1.0)
    end

    # Duration (ms) from which a request is written regardless of sampling.
    # nil = that trigger is off ("off" or a negative value); 0 = every request
    # qualifies. A value that is not a number falls back to the default rather
    # than to 0, so a typo cannot turn into "log every request".
    def request_slow_ms(env = ENV)
      raw = env[REQUEST_SLOW_KEY].to_s.strip
      return DEFAULT_REQUEST_SLOW_MS if raw.empty?
      return nil if raw.casecmp(OFF).zero?

      value = Integer(raw, exception: false)
      return DEFAULT_REQUEST_SLOW_MS if value.nil?

      value.negative? ? nil : value
    end
  end
end
