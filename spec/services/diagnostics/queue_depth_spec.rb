require "rails_helper"

# Issue #222: the queue depth that rides along in every container_memory line.
# Exercised against the real Solid Queue tables (they are in db/schema.rb, so
# the test database has them) — a mocked query would not catch a wrong table
# name or a broken count.
RSpec.describe Diagnostics::QueueDepth do
  let(:worker) do
    SolidQueue::Process.create!(kind: "Worker", pid: 4242, hostname: "queue-depth-host",
                                name: "worker-queue-depth", last_heartbeat_at: Time.current)
  end

  def create_job(scheduled_at: nil)
    # SolidQueue::Job has `after_create :prepare_for_execution`: a due job gets a
    # ReadyExecution immediately, a future one gets a ScheduledExecution.
    SolidQueue::Job.create!(queue_name: "default", class_name: "QueueProbeJob", arguments: [],
                            active_job_id: SecureRandom.uuid, scheduled_at: scheduled_at)
  end

  # Claiming and failing replace the ready execution the job was created with,
  # exactly as the dispatcher/worker would.
  def claim(job)
    job.ready_execution&.delete
    SolidQueue::ClaimedExecution.create!(job: job, process: worker)
  end

  def fail_job(job)
    job.ready_execution&.delete
    SolidQueue::FailedExecution.create!(job: job)
  end

  it "counts the ready, claimed, failed, scheduled and blocked executions" do
    create_job
    claim(create_job)
    fail_job(create_job)
    create_job(scheduled_at: 1.hour.from_now)

    expect(described_class.call).to include(ready: 1, claimed: 1, failed: 1, scheduled: 1, blocked: 0)
  end

  it "reads every counter in one statement" do
    counted = []
    callback = lambda do |_name, _start, _finish, _id, payload|
      counted << payload[:sql].to_s if payload[:sql].to_s.match?(/COUNT/i)
    end

    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      described_class.call
    end

    expect(counted.size).to eq(1)
    expect(counted.first).to include("solid_queue_ready_executions", "solid_queue_failed_executions")
  end

  it "returns nil when the queue tables cannot be read" do
    allow(SolidQueue::Job).to receive(:connection_pool).and_raise(ActiveRecord::ConnectionNotEstablished)

    expect(described_class.call).to be_nil
  end
end
