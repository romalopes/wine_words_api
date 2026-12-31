require "rails_helper"
require "stringio"

RSpec.describe Diagnostics::ProcessSampler do
  it "is a no-op unless RSS_SAMPLER_INTERVAL is set" do
    expect(described_class.start(interval: nil)).to be_nil
    expect(described_class.start(interval: "")).to be_nil
    expect(described_class.start(interval: "0")).to be_nil
  end

  it "samples the current process: pid, kind, RSS, threads and GC counters" do
    sample = described_class.new.sample

    expect(sample[:event]).to eq("process_memory")
    expect(sample[:pid]).to eq(Process.pid)
    expect(sample[:threads]).to be_a(Integer)
    expect(sample[:rss_mb]).to be_a(Numeric)
    expect(sample[:gc]).to include(:heap_live_slots, :major_gc_count, :time_ms)
  end

  # Issue #220: the sample carries Puma's request-concurrency counters. Outside
  # a Puma server (Solid Queue processes, rake tasks, this spec) there is no
  # launcher, so the key must be nil rather than raising.
  it "reports nil puma counters outside a Puma server" do
    expect(described_class.new.sample[:puma]).to be_nil
  end

  it "exposes Puma's request counters when a launcher is registered" do
    allow(Puma).to receive(:stats_hash).and_return(
      { "started_at" => "2026-12-31T00:00:00Z", "running" => 3, "backlog" => 1,
        "pool_capacity" => 2, "max_threads" => 3, "requests_count" => 41 }
    )

    expect(described_class.new.sample[:puma]).to include(
      running: 3, backlog: 1, pool_capacity: 2, max_threads: 3, requests_count: 41
    )
  end

  it "writes one JSON line per sample so Render's log can be grepped" do
    io = StringIO.new
    sampler = described_class.new(logger: Logger.new(io), interval: 60)

    sampler.log_sample

    line = io.string.lines.last
    # Logger prefixes the severity; the payload is the JSON from the first `{`.
    parsed = JSON.parse(line[line.index("{")..])
    expect(parsed).to include("event" => "process_memory", "pid" => Process.pid)
    expect(parsed["gc"]).to include("heap_live_slots", "time_ms")
  end

  it "classifies a process from its $0 procline" do
    expect(Diagnostics::Processes.kind_from_cmdline("solid-queue-worker(1.7.0): waiting for jobs in *"))
      .to eq("solid_queue_worker")
    expect(Diagnostics::Processes.kind_from_cmdline("solid-queue-supervisor(1.7.0): supervising"))
      .to eq("solid_queue_supervisor")
    expect(Diagnostics::Processes.kind_from_cmdline("puma 8.0.2 (tcp://0.0.0.0:3000)")).to eq("puma")
    expect(Diagnostics::Processes.kind_from_cmdline("rspec")).to be_nil
  end
end
