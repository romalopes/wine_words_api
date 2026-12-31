# Solid Queue depth for the periodic container line (issue #222): how many jobs
# are ready, claimed, failed, scheduled and blocked, in a single round trip.
#
# Only the small bookkeeping tables are counted — never `solid_queue_jobs`,
# which holds every finished job until the hourly cleanup. The numbers are for
# spotting a stalled dispatcher or a retry storm next to the RSS line; they are
# not an alerting signal. One query per interval per service.
#
# Every failure returns nil: a memory report is most useful exactly when the
# database is not answering, and telemetry must never take the sampler down.
module Diagnostics
  module QueueDepth
    module_function

    COUNTERS = {
      ready: "SolidQueue::ReadyExecution",
      claimed: "SolidQueue::ClaimedExecution",
      failed: "SolidQueue::FailedExecution",
      scheduled: "SolidQueue::ScheduledExecution",
      blocked: "SolidQueue::BlockedExecution"
    }.freeze

    # => { ready: 3, claimed: 1, failed: 2, scheduled: 5, blocked: 0 }
    #    or nil when the queue tables cannot be read.
    def call
      SolidQueue::Job.connection_pool.with_connection do |connection|
        row = connection.select_one(counts_sql(connection))
        row.transform_keys(&:to_sym).transform_values(&:to_i)
      end
    rescue StandardError
      nil
    end

    # One statement, one connection checkout: five scalar sub-selects over the
    # execution tables. Table names come from the Solid Queue models themselves
    # (quoted through the connection), so a renamed table cannot be misread.
    def counts_sql(connection)
      selects = COUNTERS.map do |counter, model_name|
        table = connection.quote_table_name(model_name.constantize.table_name)
        "(SELECT COUNT(*) FROM #{table}) AS #{counter}"
      end

      "SELECT #{selects.join(", ")}"
    end
  end
end
