class ApplicationJob < ActiveJob::Base
  # Automatically retry jobs that encountered a deadlock
  # retry_on ActiveRecord::Deadlocked

  # Most jobs are safe to ignore if the underlying records are no longer available
  # discard_on ActiveJob::DeserializationError

  # One JSON line per job with RSS/GC before and after the run (issue #222).
  # No-op unless memory monitoring is enabled; retries, discards and exception
  # handling are untouched. See Diagnostics::JobInstrumentation.
  include Diagnostics::JobInstrumentation
end
