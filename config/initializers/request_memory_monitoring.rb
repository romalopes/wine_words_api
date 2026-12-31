# Registers the per-request memory line (issue #221, phase 5) — see
# Diagnostics::RequestInstrumentation.
#
# `insert_before 0` (not `use`) so the line covers the whole stack: a request
# rejected by Rack::Attack (429), a CORS preflight or the force_ssl redirect
# still allocates in the Puma process and can therefore still be the request
# that preceded a memory restart. The request id is read from the env after the
# app returns, so ActionDispatch::RequestId has already set it.
#
# The middleware stack is built before Rails sets up autoloading for this app,
# so the class cannot be resolved by name here (Rails raises
# `uninitialized constant Diagnostics` — the same reason
# config/initializers/action_mailer.rb defers its work to after_initialize).
# The file is therefore required explicitly, exactly like the lib/ mail
# transports in config/application.rb: Zeitwerk dedups by file path, so this
# require does not conflict with the autoloader later in the boot.
#
# The middleware itself is a pass-through unless MEMORY_MONITORING_ENABLED (and
# MEMORY_MONITORING_REQUEST_RATE, which can be "off") enables it, and it never
# runs in the test suite — the specs drive the class directly, the same rule the
# process sampler follows.
unless Rails.env.test?
  require Rails.root.join("app/services/diagnostics/request_instrumentation")
  Rails.application.config.middleware.insert_before 0, Diagnostics::RequestInstrumentation
end
