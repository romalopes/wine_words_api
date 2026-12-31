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
#
# Nothing here touches Puma, Solid Queue or the queue configuration — these
# variables only decide what gets logged.
module Diagnostics
  module MemoryMonitoring
    ENABLED_KEY = "MEMORY_MONITORING_ENABLED"
    INTERVAL_KEY = "MEMORY_MONITORING_INTERVAL"
    JOB_LOG_KEY = "MEMORY_MONITORING_JOB_LOG_MS"
    LEGACY_INTERVAL_KEY = "RSS_SAMPLER_INTERVAL"
    LEGACY_JOB_LOG_KEY = "SLOW_JOB_LOG_MS"

    DEFAULT_INTERVAL = 60
    MIN_INTERVAL = 5
    TRUTHY = %w[true 1 yes on].freeze
    OFF = "off".freeze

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
  end
end
