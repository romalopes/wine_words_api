# Per-job memory line (issue #222): one JSON line per Active Job with the RSS,
# heap live slots and GC count before and after the run, plus the duration and
# whether it raised. That is the signal a job slowly bloating the worker leaves
# — Rails' per-request GC log line never mentions jobs at all.
#
# Included into ApplicationJob, which every job in this app inherits from. The
# callback is registered with `around_perform :method` because Active Job only
# runs callbacks that were explicitly registered — a bare instance method named
# around_perform would never be called.
#
# Nothing is rescued here: the block is yielded inside `begin/ensure`, so
# `retry_on`, `discard_on` and `rescue_from` (which live outside the `perform`
# callback chain) still receive exactly the exception the job raised, and `$!`
# in the `ensure` is that exception (nil on success).
#
# Job arguments, credentials and personal data are never logged: the payload is
# the class name, the queue, the job id and the numbers.
module Diagnostics
  module JobInstrumentation
    extend ActiveSupport::Concern

    included do
      around_perform :job_memory_around_perform
    end

    private

    def job_memory_around_perform
      return yield unless Diagnostics::MemoryMonitoring.job_monitoring?

      before = job_memory_snapshot
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      begin
        yield
      ensure
        log_job_memory_line(before, started, $!)
      end
    end

    # Two reads of /proc/self/status and one GC.stat — about 0.1 ms, no I/O
    # beyond the proc read, no database query.
    def job_memory_snapshot
      stat = GC.stat
      {
        rss_kb: Diagnostics::Memory.rss_kb,
        heap_live_slots: stat[:heap_live_slots],
        gc_count: stat[:count]
      }
    rescue StandardError
      {}
    end

    # A job faster than MEMORY_MONITORING_JOB_LOG_MS (when one is set) writes
    # nothing at all. Never raises: telemetry must not break a job.
    def log_job_memory_line(before, started, failure)
      duration_ms = job_memory_duration_ms(started)
      threshold = Diagnostics::MemoryMonitoring.job_log_threshold_ms
      return if threshold.positive? && duration_ms < threshold

      after = job_memory_snapshot
      Rails.logger.info(job_memory_payload(before, after, duration_ms, failure).to_json)
    rescue StandardError
      nil
    end

    def job_memory_duration_ms(started)
      (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000.0
    end

    def job_memory_payload(before, after, duration_ms, failure)
      rss_before = Diagnostics::Memory.mb(before[:rss_kb])
      rss_after = Diagnostics::Memory.mb(after[:rss_kb])

      {
        event: "job_memory",
        ts: Time.current.utc.iso8601,
        job_class: self.class.name,
        queue: queue_name,
        job_id: job_id,
        pid: Process.pid,
        kind: Diagnostics::Processes.current_kind,
        duration_ms: duration_ms.round(1),
        success: failure.nil?,
        error_class: failure&.class&.name,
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
