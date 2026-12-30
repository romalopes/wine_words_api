# Periodic per-process memory line (RSS_SAMPLER_INTERVAL seconds; unset = off).
#
# Started here — after the app is initialized, before Puma forks the Solid Queue
# supervisor — so Puma and every forked Solid Queue process reports its own RSS
# and GC counters, which is the evidence a Render restart needs and which
# nothing else in the stack records. See Diagnostics::ProcessSampler.
Rails.application.config.after_initialize do
  Diagnostics::ProcessSampler.start unless Rails.env.test?
end
