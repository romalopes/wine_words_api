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
#     RSS / thread counts / start time and classifies everything else by
#     command line.
#
# GC statistics are per-process by construction: `GC.stat` can only be read by
# the process that calls it, so they are reported for the current process
# (Puma) only. The other processes report memory only.
#
# The report never contains command lines, file paths, environment variables or
# credentials — only PIDs, names, kinds, RSS and GC counters.
require "etc"

module Diagnostics
  class Processes
    PROC_ROOT = "/proc".freeze

    # /proc/<pid>/stat reports the start time in clock ticks since boot
    # (field 22), measured against /proc/uptime. sysconf(_SC_CLK_TCK) is 100 on
    # every mainstream Linux; the rescue keeps the report working where the
    # constant or the call does not exist (macOS dev, which has no /proc).
    CLK_TCK = begin
      Etc.sysconf(Etc::SC_CLK_TCK) || 100
    rescue StandardError
      100
    end

    # Solid Queue's registered `kind` values → the labels used in the report.
    REGISTERED_KINDS = {
      "Supervisor" => "solid_queue_supervisor",
      "Dispatcher" => "solid_queue_dispatcher",
      "Worker" => "solid_queue_worker",
      "Scheduler" => "solid_queue_scheduler"
    }.freeze

    # The kinds that are Ruby processes of this application: they run the
    # memory sampler and can read their own GC counters.
    RUBY_KINDS = %w[
      puma solid_queue_supervisor solid_queue_dispatcher solid_queue_worker
      solid_queue_scheduler ruby_other
    ].freeze

    # Fallback classification from the command line. Solid Queue sets `$0` to
    # "solid-queue-<kind>(<version>): …" (solid_queue/processes/procline.rb), and
    # the Render web service runs Thruster in front of Puma
    # (Dockerfile CMD: ./bin/thrust ./bin/rails server).
    #
    # `ruby_other` (issue #222) covers every other process running this app's
    # Ruby — a release-phase `bin/rails db:prepare`, `rails runner`, a console.
    # It is matched last so the specific kinds above always win, and it is
    # narrow enough that an unrelated command is still reported as kind nil.
    CMDLINE_KINDS = [
      [ /solid-queue-supervisor/, "solid_queue_supervisor" ],
      [ /solid-queue-dispatcher/, "solid_queue_dispatcher" ],
      [ /solid-queue-worker/, "solid_queue_worker" ],
      [ /solid-queue-scheduler/, "solid_queue_scheduler" ],
      [ /thrust/, "thruster" ],
      [ /puma/, "puma" ],
      [ /\bruby\b|\bbundle\b|bin\/rails|bin\/jobs|\brake\b|\birb\b|\bpry\b/, "ruby_other" ]
    ].freeze

    def self.report(**options)
      new(**options).report
    end

    # Classifies a command line (or `$0` procline) into one of the process
    # kinds above. Shared with Diagnostics::ProcessSampler, which labels its
    # own process from `$0` the same way.
    def self.kind_from_cmdline(cmdline)
      return nil if cmdline.blank?

      CMDLINE_KINDS.find { |pattern, _kind| cmdline.match?(pattern) }&.last
    end

    # Classification of the process that calls this. `$0` is rewritten by Puma
    # and Solid Queue, so it is exactly what CMDLINE_KINDS matches on — no /proc
    # read needed.
    def self.current_kind
      kind_from_cmdline([ $0, *ARGV ].join(" "))
    rescue StandardError
      nil
    end

    # `ps` reports uptime as etime, "[[dd-]hh:]mm:ss" — only used where /proc
    # does not exist (macOS development).
    def self.uptime_from_etime(etime)
      return nil if etime.blank?

      if etime.to_s.include?("-")
        days, clock = etime.to_s.split("-", 2)
      else
        days = nil
        clock = etime.to_s
      end

      parts = clock.split(":").map(&:to_i)
      seconds = parts.reverse.each_with_index.sum { |value, index| value * (60**index) }
      days ? (days.to_i * 86_400) + seconds : seconds
    rescue StandardError
      nil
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
      started_at, uptime_s = proc_start_times(File.join(dir, "stat"))
      {
        pid: entry.to_i,
        ppid: status[/^PPid:\s+(\d+)/, 1]&.to_i,
        name: status[/^Name:\s+(.+?)\s*$/, 1],
        rss_kb: status[/^VmRSS:\s+(\d+)/, 1]&.to_i,
        threads: status[/^Threads:\s+(\d+)/, 1]&.to_i,
        uptime_s: uptime_s,
        started_at: started_at,
        kind: kind_from_cmdline(File.binread(File.join(dir, "cmdline")).tr("\0", " ").strip)
      }
    rescue StandardError
      nil # the process exited while we were reading it
    end

    # Start time and uptime of a process from /proc/<pid>/stat (field 22,
    # clock ticks since boot) and /proc/uptime.
    #
    # The comm field (field 2) is free text — it can contain spaces and
    # parentheses — so the fields are counted from the LAST ")". After that,
    # fields[0] is field 3 (state), which makes field 22 fields[19].
    def proc_start_times(stat_path)
      uptime = uptime_seconds
      return [ nil, nil ] if uptime.nil?

      raw = File.read(stat_path)
      fields = raw[(raw.rindex(")") + 1)..].to_s.split
      start_ticks = fields[19].to_i
      return [ nil, nil ] if start_ticks <= 0

      uptime_s = [ (uptime - (start_ticks.to_f / CLK_TCK)).round, 0 ].max
      [ (Time.now - uptime_s).utc.iso8601, uptime_s ]
    rescue StandardError
      [ nil, nil ]
    end

    # Seconds since boot — the reference /proc/<pid>/stat measures a process
    # start time from. nil where /proc does not exist (macOS development).
    def uptime_seconds
      return @uptime_seconds if defined?(@uptime_seconds)

      @uptime_seconds = File.read(File.join(@proc_root, "uptime")).split.first&.to_f
    rescue StandardError
      @uptime_seconds = nil
    end

    # macOS (local development) has no /proc. `ps` is invoked with fixed
    # arguments in array form, so nothing is ever shell-interpolated.
    def ps_table
      output = IO.popen([ "ps", "-eo", "pid=,ppid=,rss=,etime=,command=" ], &:read)
      output.to_s.lines.filter_map do |line|
        pid, ppid, rss, etime, command = line.strip.split(/\s+/, 5)
        next unless pid.to_s.match?(/\A\d+\z/)

        uptime_s = self.class.uptime_from_etime(etime)
        { pid: pid.to_i, ppid: ppid.to_i, name: nil, rss_kb: rss.to_i, threads: nil,
          uptime_s: uptime_s,
          started_at: uptime_s ? (Time.now - uptime_s).utc.iso8601 : nil,
          kind: kind_from_cmdline(command.to_s) }
      end
    rescue StandardError
      []
    end

    def kind_from_cmdline(cmdline)
      self.class.kind_from_cmdline(cmdline)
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

        row.merge(kind: kind, name: entry&.dig(:name) || row[:name], rss_mb: mb(row[:rss_kb]))
      end.sort_by { |row| row[:pid] }
    end

    def current_process(table, registered)
      row = table.find { |entry| entry[:pid] == @current_pid } ||
            { pid: @current_pid, ppid: Process.ppid, name: nil, rss_kb: nil, threads: nil,
              uptime_s: nil, started_at: nil, kind: nil }
      entry = registered[@current_pid]

      row.merge(kind: entry&.dig(:kind) || row[:kind] || kind_from_ps(@current_pid),
                name: entry&.dig(:name) || row[:name],
                rss_mb: mb(row[:rss_kb]),
                gc: gc_stats)
    end

    def mb(rss_kb)
      Memory.mb(rss_kb)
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
      Memory.gc_stats
    end
  end
end
