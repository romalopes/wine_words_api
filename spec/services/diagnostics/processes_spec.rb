require "rails_helper"
require "tmpdir"
require "fileutils"

# The Linux reader is exercised against a fake /proc tree so the suite behaves
# identically on macOS (where /proc does not exist).
RSpec.describe Diagnostics::Processes do
  let(:proc_root) { Dir.mktmpdir("proc") }
  let(:hostname) { "test-host" }

  after { FileUtils.remove_entry(proc_root) if File.directory?(proc_root) }

  def write_process(pid, cmdline:, ppid: 1, rss_kb: 1024, threads: 5, start_ticks: nil)
    dir = File.join(proc_root, pid.to_s)
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, "status"),
               "Name: ruby\nPPid:\t#{ppid}\nThreads:\t#{threads}\nVmRSS:\t#{rss_kb} kB\n")
    File.binwrite(File.join(dir, "cmdline"), "#{cmdline.split(' ').join("\0")}\0")
    return if start_ticks.nil?

    # /proc/<pid>/stat: "pid (comm) state ppid … itrealvalue starttime …" — the
    # 19 fields before starttime are fields 3..21, starttime is field 22.
    fields = [ "S", ppid, 36, 36, 0, -1, 4_194_304 ] + [ 0 ] * 12
    File.write(File.join(dir, "stat"), "#{pid} (ruby) #{fields.join(' ')} #{start_ticks} 123456 789\n")
  end

  def write_uptime(seconds)
    File.write(File.join(proc_root, "uptime"), "#{seconds}.00 #{seconds}.00\n")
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

  # Issue #222: a release-phase `bin/rails db:prepare` or a `rails runner` is
  # still a Ruby process of this app and has to be visible — while an unrelated
  # command must not be reported at all.
  it "classifies other Ruby processes without inventing kinds for unrelated commands" do
    write_process(70, cmdline: "ruby bin/rails db:prepare", rss_kb: 204_800)
    write_process(71, cmdline: "bundle exec rake solid_queue:clear", rss_kb: 102_400)
    write_process(99, cmdline: "bash", rss_kb: 4_096)

    expect(report[:processes].map { |process| [ process[:pid], process[:kind] ] })
      .to eq([ [ 70, "ruby_other" ], [ 71, "ruby_other" ] ])
  end

  it "reports the process name from /proc/<pid>/status" do
    write_process(36, cmdline: "puma 8.0.2", rss_kb: 204_800)

    expect(report[:processes].first[:name]).to eq("ruby")
  end

  it "reports the process start time and uptime from /proc" do
    write_uptime(100_000)
    write_process(36, cmdline: "puma 8.0.2", rss_kb: 204_800,
                      start_ticks: 90_000 * described_class::CLK_TCK)

    process = report[:processes].first

    expect(process[:uptime_s]).to eq(10_000)
    expect(Time.iso8601(process[:started_at])).to be_within(5).of(Time.now - 10_000)
  end

  it "skips a process that vanishes while it is being read" do
    write_process(36, cmdline: "puma 8.0.2", rss_kb: 204_800)
    vanished = File.join(proc_root, "77")
    FileUtils.mkdir_p(vanished)
    File.write(File.join(vanished, "cmdline"), "puma\0")

    expect(report[:processes].map { |process| process[:pid] }).to eq([ 36 ])
  end

  it "reports old_objects in the GC counters" do
    write_process(36, cmdline: "puma 8.0.2", rss_kb: 204_800)

    expect(report[:current][:gc]).to include(:old_objects, :old_objects_limit, :heap_allocated_pages)
  end

  describe ".uptime_from_etime" do
    it "parses the ps etime formats" do
      expect(described_class.uptime_from_etime("2-03:04:05")).to eq(183_845)
      expect(described_class.uptime_from_etime("03:04")).to eq(184)
      expect(described_class.uptime_from_etime("05")).to eq(5)
      expect(described_class.uptime_from_etime(nil)).to be_nil
    end
  end
end
