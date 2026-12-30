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
