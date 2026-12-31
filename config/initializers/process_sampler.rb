# Starts the periodic memory monitor (issue #222) in every Ruby process of the
# service: one `process_memory` line per process per interval (its own RSS and
# GC counters) plus one `container_memory` line per container (RSS of every
# process in the namespace + the Solid Queue depth).
#
# Started here — after the app is initialized, before Puma forks the Solid Queue
# supervisor — so Puma and every forked Solid Queue process reports its own
# numbers, which is the evidence a Render restart needs and which nothing else
# in the stack records. See Diagnostics::ProcessSampler.
#
# Opt-in via MEMORY_MONITORING_ENABLED (or the legacy RSS_SAMPLER_INTERVAL), see
# Diagnostics::MemoryMonitoring. Never started by the test suite.
Rails.application.config.after_initialize do
  next if Rails.env.test?
  next unless Diagnostics::MemoryMonitoring.enabled?

  Diagnostics::ProcessSampler.start(interval: Diagnostics::MemoryMonitoring.interval)
end
