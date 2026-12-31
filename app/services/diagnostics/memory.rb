# Process memory readers shared by Diagnostics::Processes (the admin report) and
# Diagnostics::ProcessSampler (the periodic log line), so both report the same
# numbers for the same process.
module Diagnostics
  module Memory
    module_function

    # Resident set size in kB for any process in this container. /proc is the
    # source on Linux (what Render runs); `ps` covers macOS development.
    def rss_kb(pid = Process.pid)
      status = File.read("/proc/#{pid}/status")
      status[/^VmRSS:\s+(\d+)/, 1]&.to_i
    rescue StandardError
      ps_rss_kb(pid)
    end

    def ps_rss_kb(pid)
      output = IO.popen([ "ps", "-o", "rss=", "-p", pid.to_s ], &:read)
      value = output.to_s.strip
      value.match?(/\A\d+\z/) ? value.to_i : nil
    rescue StandardError
      nil
    end

    def mb(rss_kb)
      rss_kb ? (rss_kb / 1024.0).round(1) : nil
    end

    # A small, stable subset of GC.stat — the keys that move during a request
    # (`heap_live_slots` growth is what precedes an OOM restart). `time` is
    # total GC time in milliseconds, the same counter Rails prints as "GC: x ms".
    #
    # `old_objects` / `old_objects_limit` (issue #222) are the promotion
    # pressure: when live slots are flat but old objects keep growing, the heap
    # is being promoted to the old generation faster than it is collected,
    # which is what turns a slow leak into a bigger resident set.
    def gc_stats
      stat = GC.stat
      {
        count: stat[:count],
        minor_gc_count: stat[:minor_gc_count],
        major_gc_count: stat[:major_gc_count],
        heap_live_slots: stat[:heap_live_slots],
        heap_free_slots: stat[:heap_free_slots],
        heap_allocated_pages: stat[:heap_allocated_pages],
        old_objects: stat[:old_objects],
        old_objects_limit: stat[:old_objects_limit],
        total_allocated_objects: stat[:total_allocated_objects],
        total_freed_objects: stat[:total_freed_objects],
        malloc_increase_bytes: stat[:malloc_increase_bytes],
        time_ms: stat[:time]
      }
    rescue StandardError
      {}
    end

    # Live threads in this process — Puma's request threads, Solid Queue's
    # worker/dispatcher/scheduler threads plus the sampler's own. A count that
    # grows without returning is the other way a Ruby process leaks.
    def thread_count
      Thread.list.size
    rescue StandardError
      0
    end
  end
end
