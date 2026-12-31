# Periodic per-process memory line, opt-in via MEMORY_MONITORING_ENABLED (or the
# legacy RSS_SAMPLER_INTERVAL, seconds). See Diagnostics::MemoryMonitoring.
#
# Why this exists: a Render restart is diagnosed from memory, and today that
# evidence does not exist. Rails logs GC time only per *request* and only for
# the process that served it; the Solid Queue processes log nothing, and when
# no request is in flight nothing is recorded at all. `GC.stat` is per process
# and cannot be read from outside, so each process has to report for itself.
#
# Two lines per interval:
#
#   * `process_memory` — this process only (RSS, threads, GC counters, and
#     Puma's request counters when this process serves requests). Emitted by
#     every Ruby process, so Puma and Solid Queue each report their own numbers
#     and never each other's.
#       {"event":"process_memory","ts":"2026-12-31T12:00:00Z","pid":36,
#        "kind":"puma","rss_mb":182.4,"threads":7,
#        "puma":{"running":1,"backlog":0,"pool_capacity":2,"max_threads":3},
#        "gc":{"heap_live_slots":412000,"old_objects":91000,"count":31}}
#
#   * `container_memory` — every process in this service's namespace plus the
#     Solid Queue depth, emitted once per container by the root Ruby process so
#     a forked worker does not repeat the same table.
#       {"event":"container_memory","ts":"…","pid":36,"kind":"puma",
#        "processes":[{"pid":29,"ppid":1,"kind":"thruster","rss_mb":9.2},
#                     {"pid":36,"ppid":29,"kind":"puma","rss_mb":182.4}],
#        "totals":{"process_count":2,"rss_mb":191.6},
#        "queue":{"ready":3,"claimed":1,"failed":2,"scheduled":5,"blocked":0}}
#
# Reading it: RSS climbing towards the instance limit right before a restart is
# an OOM; flat RSS with a restart means something else (deploy, health check).
#
# Disabled by default — with monitoring off `start` is a no-op, so development
# and the test suite are unchanged.
module Diagnostics
  class ProcessSampler
    ENV_KEY = "RSS_SAMPLER_INTERVAL".freeze
    THREAD_NAME = "process-sampler".freeze

    def self.start(logger: Rails.logger, interval: ENV.fetch(ENV_KEY, nil))
      seconds = interval.to_i
      return if seconds <= 0

      new(logger: logger, interval: seconds).start
    end

    # True when a sampler thread is already running in *this* process. Threads
    # do not survive `fork`, so the same check is the fork-safe duplicate guard:
    # a forked child sees no such thread and is free to start its own.
    def self.running?
      Thread.list.any? { |thread| thread.name == THREAD_NAME && thread.alive? }
    end

    def initialize(logger: Rails.logger, interval: 60, proc_root: Diagnostics::Processes::PROC_ROOT)
      @logger = logger
      @interval = interval
      @proc_root = proc_root
    end

    # Starts the reporter thread for this process and, once, re-arms it after a
    # fork: Solid Queue processes are forked from Puma *after* the initializers
    # ran, and a thread does not survive `fork` — without this only Puma would
    # ever report.
    def start
      return @thread if @thread&.alive?
      return if self.class.running?

      arm_fork_hook
      @thread = Thread.new do
        loop do
          log_sample
          log_container_sample
          sleep @interval
        end
      end
      # Named from outside the thread: the duplicate guard (#running?) and the
      # specs must see the name the moment `start` returns, not whenever the
      # new thread first gets scheduled.
      @thread.name = THREAD_NAME
      @thread
    end

    def sample
      {
        event: "process_memory",
        ts: timestamp,
        pid: Process.pid,
        kind: Diagnostics::Processes.current_kind,
        rss_mb: Diagnostics::Memory.mb(Diagnostics::Memory.rss_kb),
        threads: Diagnostics::Memory.thread_count,
        puma: puma_stats,
        gc: Diagnostics::Memory.gc_stats
      }
    end

    def log_sample
      @logger.info(sample.to_json)
    rescue StandardError
      nil # never let telemetry take the process down
    end

    # One line per container per interval: the RSS of every process in this
    # service's namespace, the total (the number a Render 512 MB instance limit
    # is enforced against) and the Solid Queue depth.
    #
    # nil when this process is not the one that reports the container (see
    # #spokesperson?), so a forked worker never repeats the same table.
    def container_sample
      report = Diagnostics::Processes.report(proc_root: @proc_root)
      processes = report[:processes]
      return nil unless spokesperson?(processes)

      {
        event: "container_memory",
        ts: timestamp,
        pid: Process.pid,
        kind: Diagnostics::Processes.current_kind,
        processes: processes.map { |process| container_process(process) },
        totals: report[:totals].slice(:process_count, :rss_mb),
        queue: Diagnostics::QueueDepth.call
      }
    end

    def log_container_sample
      sample = container_sample
      return if sample.nil?

      @logger.info(sample.to_json)
    rescue StandardError
      nil
    end

    private

    def timestamp
      Time.current.utc.iso8601
    end

    def container_process(process)
      process.slice(:pid, :ppid, :kind, :name, :rss_mb, :threads, :uptime_s)
    end

    # The container line is written by the root of the Ruby process tree — the
    # lowest PID among the Ruby kinds (Puma on the web service, the Solid Queue
    # supervisor on the worker, in fork and async mode alike). An empty table
    # (no readable /proc, no ps) falls back to emitting, so the line is never
    # silently lost.
    def spokesperson?(processes)
      ruby_pids = processes.filter_map do |process|
        process[:pid] if Diagnostics::Processes::RUBY_KINDS.include?(process[:kind])
      end

      ruby_pids.empty? || ruby_pids.min == Process.pid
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
        child = self.class.new(logger: @logger, interval: @interval, proc_root: @proc_root)
        child.instance_variable_set(:@fork_hook_armed, true)
        child.start
      end
    end
  end
end
