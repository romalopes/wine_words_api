# Periodic per-process memory line, opt-in via RSS_SAMPLER_INTERVAL (seconds).
#
# Why this exists: a Render restart is diagnosed from memory, and today that
# evidence does not exist. Rails logs GC time only per *request* and only for
# the process that served it; the Solid Queue processes log nothing, and when
# no request is in flight nothing is recorded at all. `GC.stat` is per process
# and cannot be read from outside, so each process has to report for itself.
#
# Each sample is one JSON line so it can be grepped from the Render log:
#   {"event":"process_memory","pid":36,"kind":"puma","rss_mb":182.4,
#    "threads":7,"gc":{"heap_live_slots":412000,"major_gc_count":3,"time_ms":1320}}
#
# Reading it: RSS climbing towards the instance limit right before a restart is
# an OOM; flat RSS with a restart means something else (deploy, health check).
#
# Disabled by default — with RSS_SAMPLER_INTERVAL unset `start` is a no-op, so
# development and the test suite are unchanged.
module Diagnostics
  class ProcessSampler
    ENV_KEY = "RSS_SAMPLER_INTERVAL"

    def self.start(logger: Rails.logger, interval: ENV.fetch(ENV_KEY, nil))
      seconds = interval.to_i
      return if seconds <= 0

      new(logger: logger, interval: seconds).start
    end

    def initialize(logger: Rails.logger, interval: 60)
      @logger = logger
      @interval = interval
    end

    # Starts the reporter thread for this process and, once, re-arms it after a
    # fork: Solid Queue processes are forked from Puma *after* the initializers
    # ran, and a thread does not survive `fork` — without this only Puma would
    # ever report.
    def start
      return @thread if @thread&.alive?

      arm_fork_hook
      @thread = Thread.new do
        Thread.current.name = "process-sampler"
        loop do
          log_sample
          sleep @interval
        end
      end
    end

    def sample
      {
        event: "process_memory",
        pid: Process.pid,
        kind: Diagnostics::Processes.kind_from_cmdline(current_cmdline),
        rss_mb: Diagnostics::Memory.mb(Diagnostics::Memory.rss_kb),
        threads: Thread.list.size,
        puma: puma_stats,
        gc: Diagnostics::Memory.gc_stats
      }
    end

    def log_sample
      @logger.info(sample.to_json)
    rescue StandardError
      nil # never let telemetry take the process down
    end

    private

    # `$0` is rewritten by both Puma and Solid Queue ("solid-queue-worker(1.7.0):
    # waiting for jobs in *"), which is exactly what the classifier matches.
    def current_cmdline
      [ $0, *ARGV ].join(" ")
    rescue StandardError
      ""
    end

    # Request concurrency (issue #220): Puma's own counters — busy threads,
    # queued backlog, idle capacity — read from the process that serves
    # requests. nil outside Puma (the Solid Queue processes, rake tasks) or
    # before a launcher has registered itself; telemetry must never be able to
    # take the serving process down.
    def puma_stats
      return unless defined?(Puma)

      stats = Puma.stats_hash
      return unless stats.is_a?(Hash)

      stats.transform_keys(&:to_sym)
           .slice(:running, :backlog, :pool_capacity, :max_threads, :requests_count)
    rescue StandardError
      nil
    end

    def arm_fork_hook
      return if @fork_hook_armed

      @fork_hook_armed = true
      return unless defined?(ActiveSupport::ForkTracker)

      ActiveSupport::ForkTracker.after_fork do
        child = self.class.new(logger: @logger, interval: @interval)
        child.instance_variable_set(:@fork_hook_armed, true)
        child.start
      end
    end
  end
end
