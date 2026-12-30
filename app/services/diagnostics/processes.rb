# Per-process memory and GC report for this container, used by the admin
# diagnostics endpoint (GET /api/v1/health/processes).
#
# Context: Render reported instance restarts with no way to see *which*
# process was using the memory. Rails only surfaces per-request numbers
# (`Completed … GC: 132.6ms`) for the thread that served the request, and
# nothing at all for the Solid Queue processes running beside Puma. On Linux
# `/proc` exposes the RSS of every sibling process, so the web process can
# report the whole observed hierarchy — Puma, the Solid Queue supervisor and
# its dispatcher / worker / scheduler — without those processes cooperating.
#
# Processes are identified dynamically; no PID is ever hardcoded (they change
# on every restart):
#   * Solid Queue registers each of its processes in `solid_queue_processes`
#     (kind, pid, hostname, name, last_heartbeat_at) — the authoritative source
#     for Supervisor / Dispatcher / Worker / Scheduler.
#   * Puma is the process answering the request (`Process.pid`).
#   * a scan of /proc (or `ps`, where /proc does not exist — macOS dev) supplies
#     RSS / thread counts and classifies everything else by command line.
#
# GC statistics are per-process by construction: `GC.stat` can only be read by
# the process that calls it, so they are reported for the current process
# (Puma) only. The other processes report memory only.
#
# The report never contains command lines, file paths, environment variables or
# credentials — only PIDs, kinds, RSS and GC counters.
module Diagnostics
  class Processes
    PROC_ROOT = "/proc".freeze

    # Solid Queue's registered `kind` values → the labels used in the report.
    REGISTERED_KINDS = {
      "Supervisor" => "solid_queue_supervisor",
      "Dispatcher" => "solid_queue_dispatcher",
      "Worker" => "solid_queue_worker",
      "Scheduler" => "solid_queue_scheduler"
    }.freeze

    # Fallback classification from the command line. Solid Queue sets `$0` to
    # "solid-queue-<kind>(<version>): …" (solid_queue/processes/procline.rb), and
    # the Render web service runs Thruster in front of Puma
    # (Dockerfile CMD: ./bin/thrust ./bin/rails server).
    CMDLINE_KINDS = [
      [ /solid-queue-supervisor/, "solid_queue_supervisor" ],
      [ /solid-queue-dispatcher/, "solid_queue_dispatcher" ],
      [ /solid-queue-worker/, "solid_queue_worker" ],
      [ /solid-queue-scheduler/, "solid_queue_scheduler" ],
      [ /thrust/, "thruster" ],
      [ /puma/, "puma" ]
    ].freeze

    def self.report(**options)
      new(**options).report
    end

    def initialize(proc_root: PROC_ROOT, hostname: Socket.gethostname, current_pid: Process.pid)
      @proc_root = proc_root
      @hostname = hostname
      @current_pid = current_pid
    end

    def report
      table = process_table
      registered = registered_processes
      processes = interesting(table, registered)
      total_rss_kb = processes.sum { |process| process[:rss_kb].to_i }

      {
        generated_at: Time.current.utc.iso8601,
        hostname: @hostname,
        current: current_process(table, registered),
        processes: processes,
        totals: {
          process_count: processes.size,
          rss_kb: total_rss_kb,
          rss_mb: mb(total_rss_kb)
        }
      }
    end

    private

    # --- process table (one row per process in the container) ---------------

    def process_table
      return ps_table unless @proc_root && File.directory?(@proc_root)

      Dir.children(@proc_root).filter_map { |entry| read_proc_entry(entry) }
    rescue StandardError
      ps_table
    end

    def read_proc_entry(entry)
      return nil unless entry.match?(/\A\d+\z/)

      dir = File.join(@proc_root, entry)
      status = File.read(File.join(dir, "status"))
      {
        pid: entry.to_i,
        ppid: status[/^PPid:\s+(\d+)/, 1]&.to_i,
        rss_kb: status[/^VmRSS:\s+(\d+)/, 1]&.to_i,
        threads: status[/^Threads:\s+(\d+)/, 1]&.to_i,
        kind: kind_from_cmdline(File.binread(File.join(dir, "cmdline")).tr("\0", " ").strip)
      }
    rescue StandardError
      nil # the process exited while we were reading it
    end

    # macOS (local development) has no /proc. `ps` is invoked with fixed
    # arguments in array form, so nothing is ever shell-interpolated.
    def ps_table
      output = IO.popen([ "ps", "-eo", "pid=,ppid=,rss=,command=" ], &:read)
      output.to_s.lines.filter_map do |line|
        pid, ppid, rss, command = line.strip.split(/\s+/, 4)
        next unless pid.to_s.match?(/\A\d+\z/)

        { pid: pid.to_i, ppid: ppid.to_i, rss_kb: rss.to_i, threads: nil,
          kind: kind_from_cmdline(command.to_s) }
      end
    rescue StandardError
      []
    end

    def kind_from_cmdline(cmdline)
      return nil if cmdline.blank?

      CMDLINE_KINDS.find { |pattern, _kind| cmdline.match?(pattern) }&.last
    end

    # --- Solid Queue registry (authoritative kinds + pids for this host) ----

    # `{}` when the queue tables are unreachable (the report must still answer:
    # a memory report is most useful exactly when something is going wrong).
    def registered_processes
      return {} unless defined?(SolidQueue::Process)

      SolidQueue::Process.where(hostname: @hostname)
                         .pluck(:pid, :kind, :name)
                         .each_with_object({}) do |(pid, kind, name), result|
        result[pid] = { kind: REGISTERED_KINDS[kind] || kind.to_s.underscore, name: name }
      end
    rescue StandardError
      {}
    end

    # --- assembly -----------------------------------------------------------

    def interesting(table, registered)
      table.filter_map do |row|
        entry = registered[row[:pid]]
        kind = entry&.dig(:kind) || row[:kind]
        next if kind.nil?

        row.merge(kind: kind, name: entry&.dig(:name), rss_mb: mb(row[:rss_kb]))
      end.sort_by { |row| row[:pid] }
    end

    def current_process(table, registered)
      row = table.find { |entry| entry[:pid] == @current_pid } ||
            { pid: @current_pid, ppid: Process.ppid, rss_kb: nil, threads: nil, kind: nil }
      entry = registered[@current_pid]

      row.merge(kind: entry&.dig(:kind) || row[:kind] || kind_from_ps(@current_pid),
                name: entry&.dig(:name),
                rss_mb: mb(row[:rss_kb]),
                gc: gc_stats)
    end

    def mb(rss_kb)
      rss_kb ? (rss_kb / 1024.0).round(1) : nil
    end

    # Only reached when the table lookup missed the current process entirely
    # (e.g. /proc unreadable and ps unavailable) — keeps `current` meaningful.
    def kind_from_ps(pid)
      output = IO.popen([ "ps", "-o", "command=", "-p", pid.to_s ], &:read)
      kind_from_cmdline(output.to_s.strip)
    rescue StandardError
      nil
    end

    # A small, stable subset of GC.stat — the keys that move during a request
    # (`heap_live_slots` growth is what precedes an OOM restart). `time` is
    # total GC time in milliseconds, the same counter Rails prints as "GC: x ms".
    def gc_stats
      stat = GC.stat
      {
        count: stat[:count],
        minor_gc_count: stat[:minor_gc_count],
        major_gc_count: stat[:major_gc_count],
        heap_live_slots: stat[:heap_live_slots],
        heap_free_slots: stat[:heap_free_slots],
        heap_allocated_pages: stat[:heap_allocated_pages],
        total_allocated_objects: stat[:total_allocated_objects],
        total_freed_objects: stat[:total_freed_objects],
        malloc_increase_bytes: stat[:malloc_increase_bytes],
        time_ms: stat[:time]
      }
    rescue StandardError
      {}
    end
  end
end
