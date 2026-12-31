require "rails_helper"
require "stringio"

# Issue #222: per-job memory line, exercised through the real ApplicationJob
# callback chain (which every job in the app inherits) rather than by calling the
# concern's methods directly — that is what proves the `around_perform`
# registration works and that retry/discard handling is untouched.
#
# Monitoring is off by default in the test suite (no MEMORY_MONITORING_ENABLED),
# so the examples turn it on explicitly.
RSpec.describe Diagnostics::JobInstrumentation do
  let(:log) { StringIO.new }
  let(:logger) { Logger.new(log) }
  let(:secret) { "super-secret-token" }

  let(:job_class) do
    stub_const("MemoryProbeJob", Class.new(ApplicationJob) do
      def perform(secret = "super-secret-token", fail_it = false)
        raise ArgumentError, "probe failure" if fail_it

        secret
      end
    end)
  end

  def last_payload
    JSON.parse(log.string.lines.last[/\{.*\}/])
  end

  before do
    allow(Diagnostics::MemoryMonitoring).to receive_messages(job_monitoring?: true, job_log_threshold_ms: 0)
    allow(Rails).to receive(:logger).and_return(logger)
  end

  it "writes one job_memory line with the before and after counters" do
    expect(job_class.perform_now).to eq(secret)

    payload = last_payload
    expect(payload).to include(
      "event" => "job_memory",
      "job_class" => "MemoryProbeJob",
      "queue" => "default",
      "pid" => Process.pid,
      "success" => true,
      "error_class" => nil
    )
    expect(payload["job_id"]).to be_present
    expect(payload["duration_ms"]).to be_a(Numeric)
    expect(payload["rss_mb_before"]).to be_a(Numeric)
    expect(payload["rss_mb_after"]).to be_a(Numeric)
    expect(payload["heap_live_slots_before"]).to be_a(Integer)
    expect(payload["heap_live_slots_after"]).to be_a(Integer)
    expect(payload["gc_count_before"]).to be_a(Integer)
    expect(payload["gc_count_after"]).to be_a(Integer)
    expect(payload["threads"]).to be_a(Integer)
  end

  it "never logs the job arguments" do
    job_class.perform_now(secret)

    expect(log.string).to include("job_memory")
    expect(log.string).not_to include(secret)
    expect(last_payload).not_to include("arguments", "args")
  end

  it "logs a failure with its class only and re-raises it untouched" do
    expect { job_class.perform_now(secret, true) }.to raise_error(ArgumentError, "probe failure")

    payload = last_payload
    expect(payload).to include("success" => false, "error_class" => "ArgumentError")
    expect(log.string).not_to include("probe failure")
  end

  it "leaves discard_on handling intact" do
    discarding = stub_const("DiscardingProbeJob", Class.new(ApplicationJob) do
      discard_on ArgumentError

      def perform
        raise ArgumentError, "discarded"
      end
    end)

    expect { discarding.perform_now }.not_to raise_error
    expect(last_payload).to include("success" => false, "error_class" => "ArgumentError")
  end

  it "writes nothing for a job faster than the threshold" do
    allow(Diagnostics::MemoryMonitoring).to receive(:job_log_threshold_ms).and_return(60_000)

    expect(job_class.perform_now).to eq(secret)
    expect(log.string).to be_empty
  end

  it "does not even read /proc when monitoring is disabled" do
    allow(Diagnostics::MemoryMonitoring).to receive(:job_monitoring?).and_return(false)
    allow(Diagnostics::Memory).to receive(:rss_kb)

    expect(job_class.perform_now).to eq(secret)
    expect(log.string).to be_empty
    expect(Diagnostics::Memory).not_to have_received(:rss_kb)
  end

  it "still runs the job when the logger raises" do
    allow(logger).to receive(:info).and_raise(IOError, "closed stream")

    expect(job_class.perform_now).to eq(secret)
  end
end
