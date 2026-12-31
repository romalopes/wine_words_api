# One JSON log line per Active Job that ran longer than SLOW_JOB_LOG_MS
# (milliseconds; default 1000, 0 disables).
#
# Why (issue #220): Rails logs GC time only per HTTP request, and Solid Queue
# logs claims/releases — a job that slowly bloats the worker's RSS otherwise
# leaves no trace at all. `perform.active_job` fires for every job any adapter
# executes, so this covers the dedicated worker service (`bin/jobs`) and the
# in-Puma Solid Queue plugin alike, with no extra gem and no per-job overhead
# beyond the notification itself. Failures are already reported by Sentry; this
# is the duration/memory signal for jobs that succeed slowly.
#
# Each line carries the RSS and GC counters at completion, so a run of
# slow-job lines whose rss_mb climbs towards the instance limit is exactly the
# evidence a Render OOM restart needs:
#   {"event":"slow_job","job_class":"Notifications::DigestJob","queue":"notifications",
#    "job_id":"...","duration_ms":1842.3,"rss_mb":412.7,"gc":{...}}
Rails.application.config.after_initialize do
  slow_ms = ENV.fetch("SLOW_JOB_LOG_MS", "1000").to_i
  next if slow_ms <= 0 || Rails.env.test?

  ActiveSupport::Notifications.subscribe("perform.active_job") do |event|
    next if event.duration < slow_ms

    job = event.payload[:job]
    Rails.logger.info(
      {
        event: "slow_job",
        job_class: job&.class&.name,
        queue: job&.queue_name,
        job_id: job&.job_id,
        duration_ms: event.duration.round(1),
        rss_mb: Diagnostics::Memory.mb(Diagnostics::Memory.rss_kb),
        gc: Diagnostics::Memory.gc_stats
      }.to_json
    )
  end
end
