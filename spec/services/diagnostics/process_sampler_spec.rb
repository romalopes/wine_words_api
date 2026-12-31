require "rails_helper"
require "stringio"
require "tmpdir"
require "fileutils"

RSpec.describe Diagnostics::ProcessSampler do
  let(:proc_root) { Dir.mktmpdir("proc") }

  after { FileUtils.remove_entry(proc_root) if File.directory?(proc_root) }

  def write_process(pid, cmdline:, rss_kb: 102_400, threads: 3)
    dir = File.join(proc_root, pid.to_s)
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, "status"),
               "Name: ruby\nPPid:\t1\nThreads:\t#{threads}\nVmRSS:\t#{rss_kb} kB\n")
    File.binwrite(File.join(dir, "cmdline"), "#{cmdline.split(' ').join("\0")}\0")
  end

  it "is a no-op unless RSS_SAMPLER_INTERVAL is set" do
    expect(described_class.start(interval: nil)).to be_nil
    expect(described_class.start(interval: "")).to be_nil
    expect(described_class.start(interval: "0")).to be_nil
    expect(described_class).not_to be_running
  end

  it "samples the current process: pid, kind, RSS, threads and GC counters" do
    sample = described_class.new.sample

    expect(sample[:event]).to eq("process_memory")
    expect(sample[:pid]).to eq(Process.pid)
    expect(sample[:threads]).to be_a(Integer)
    expect(sample[:rss_mb]).to be_a(Numeric)
    expect(sample[:gc]).to include(:heap_live_slots, :major_gc_count, :time_ms, :old_objects)
  end

  # Issue #222: every log entry carries its own timestamp, so a line copied out
  # of the Render log is still ordered and comparable.
  it "stamps every sample with a UTC timestamp" do
    expect(Time.iso8601(described_class.new.sample[:ts])).to be_within(5.seconds).of(Time.now)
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

  # Issue #222: the RSS of every relevant process in the service's namespace,
  # plus the queue depth, in one line.
  it "reports every process in the container together with the queue depth" do
    allow(Diagnostics::QueueDepth).to receive(:call)
      .and_return({ ready: 2, claimed: 1, failed: 0, scheduled: 0, blocked: 0 })
    write_process(Process.pid, cmdline: "puma 8.0.2 (tcp://0.0.0.0:3000)", rss_kb: 204_800, threads: 7)
    write_process(Process.pid + 1000, cmdline: "solid-queue-worker(1.7.0): waiting for jobs in *")

    sample = described_class.new(proc_root: proc_root).container_sample

    expect(sample[:event]).to eq("container_memory")
    expect(sample[:ts]).to be_present
    expect(sample[:pid]).to eq(Process.pid)
    expect(sample[:processes].map { |process| process[:pid] }).to eq([ Process.pid, Process.pid + 1000 ])
    expect(sample[:processes].first).to include(kind: "puma", rss_mb: 200.0, threads: 7)
    expect(sample[:totals]).to include(process_count: 2, rss_mb: 300.0)
    expect(sample[:queue]).to include(ready: 2, claimed: 1)
  end

  it "leaves the container line to the root Ruby process so a forked child never repeats it" do
    write_process(Process.pid - 9_999, cmdline: "puma 8.0.2 (tcp://0.0.0.0:3000)")
    write_process(Process.pid, cmdline: "solid-queue-worker(1.7.0): waiting for jobs in *")

    expect(described_class.new(proc_root: proc_root).container_sample).to be_nil
  end

  it "starts a single sampler thread even when start is called more than once" do
    first = described_class.new(logger: Logger.new(StringIO.new), interval: 60)
    second = described_class.new(logger: Logger.new(StringIO.new), interval: 60)
    [ first, second ].each do |sampler|
      allow(sampler).to receive(:log_sample)
      allow(sampler).to receive(:log_container_sample)
    end

    begin
      first.start
      first.start
      second.start

      expect(Thread.list.count { |thread| thread.name == described_class::THREAD_NAME }).to eq(1)
      expect(described_class).to be_running
    ensure
      Thread.list.select { |thread| thread.name == described_class::THREAD_NAME }
                  .each { |thread| thread.kill.join }
    end

    expect(described_class).not_to be_running
  end

  it "never lets a failing logger take the process down" do
    logger = instance_double(Logger)
    allow(logger).to receive(:info).and_raise(IOError, "closed stream")
    sampler = described_class.new(logger: logger, interval: 60)
    allow(sampler).to receive(:container_sample).and_return({ event: "container_memory" })

    expect { sampler.log_sample }.not_to raise_error
    expect { sampler.log_container_sample }.not_to raise_error
  end
end
