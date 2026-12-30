require "rails_helper"
require "tmpdir"
require "fileutils"

# The Linux reader is exercised against a fake /proc tree so the suite behaves
# identically on macOS (where /proc does not exist).
RSpec.describe Diagnostics::Processes do
  let(:proc_root) { Dir.mktmpdir("proc") }
  let(:hostname) { "test-host" }

  after { FileUtils.remove_entry(proc_root) if File.directory?(proc_root) }

  def write_process(pid, cmdline:, ppid: 1, rss_kb: 1024, threads: 5)
    dir = File.join(proc_root, pid.to_s)
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, "status"),
               "Name: ruby\nPPid:\t#{ppid}\nThreads:\t#{threads}\nVmRSS:\t#{rss_kb} kB\n")
    File.binwrite(File.join(dir, "cmdline"), "#{cmdline.split(' ').join("\0")}\0")
  end

  def report
    described_class.report(proc_root: proc_root, hostname: hostname, current_pid: 36)
  end

  it "identifies puma and the solid queue hierarchy by command line" do
    write_process(36, cmdline: "puma 8.0.2 (tcp://0.0.0.0:3000) [wine_words_api]", rss_kb: 204_800)
    write_process(52, cmdline: "solid-queue-supervisor(1.7.0): supervising dispatcher, worker", rss_kb: 102_400)
    write_process(59, cmdline: "solid-queue-dispatcher(1.7.0): dispatching every 1 second", rss_kb: 102_400)
    write_process(63, cmdline: "solid-queue-worker(1.7.0): waiting for jobs in *", rss_kb: 102_400)
    write_process(66, cmdline: "solid-queue-scheduler(1.7.0): scheduling recurring tasks", rss_kb: 51_200)
    write_process(99, cmdline: "bash", rss_kb: 4_096)

    body = report

    expect(body[:processes].map { |process| [ process[:pid], process[:kind] ] }).to eq([
      [ 36, "puma" ], [ 52, "solid_queue_supervisor" ], [ 59, "solid_queue_dispatcher" ],
      [ 63, "solid_queue_worker" ], [ 66, "solid_queue_scheduler" ]
    ])
    expect(body[:totals]).to include(process_count: 5, rss_kb: 563_200, rss_mb: 550.0)
    expect(body[:processes].first).to include(pid: 36, kind: "puma", rss_mb: 200.0, threads: 5)
    expect(body[:current]).to include(pid: 36, rss_kb: 204_800, rss_mb: 200.0, kind: "puma")
  end

  it "trusts the Solid Queue registry over an unhelpful command line" do
    write_process(63, cmdline: "ruby bin/jobs", rss_kb: 102_400)
    SolidQueue::Process.create!(kind: "Worker", pid: 63, hostname: hostname,
                                name: "worker-abc", last_heartbeat_at: Time.current)

    worker = report[:processes].find { |process| process[:pid] == 63 }

    expect(worker).to include(kind: "solid_queue_worker", name: "worker-abc")
  end

  it "reports GC counters for the current process only" do
    write_process(36, cmdline: "puma 8.0.2", rss_kb: 102_400)
    write_process(63, cmdline: "solid-queue-worker(1.7.0): waiting for jobs in *")

    body = report

    expect(body[:current][:gc]).to include(:count, :major_gc_count, :heap_live_slots, :time_ms)
    expect(body[:current][:gc][:heap_live_slots]).to be_a(Integer)
    expect(body[:processes].first).not_to have_key(:gc)
  end

  it "falls back to ps when /proc is unavailable" do
    body = described_class.report(proc_root: "/no/such/proc", hostname: hostname,
                                  current_pid: Process.pid)

    expect(body[:current][:pid]).to eq(Process.pid)
    expect(body[:current][:gc][:heap_live_slots]).to be_a(Integer)
    expect(body[:processes]).to be_an(Array)
  end

  it "still answers when the queue registry is unreachable" do
    allow(SolidQueue::Process).to receive(:where).and_raise(ActiveRecord::ConnectionNotEstablished)
    write_process(63, cmdline: "solid-queue-worker(1.7.0): waiting for jobs in *")

    expect(report[:processes].map { |process| process[:kind] }).to eq([ "solid_queue_worker" ])
  end
end
