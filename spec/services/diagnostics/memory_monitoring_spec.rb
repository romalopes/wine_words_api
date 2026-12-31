require "rails_helper"

# Issue #222: MEMORY_MONITORING_ENABLED / _INTERVAL / _JOB_LOG_MS, plus the
# pre-#222 RSS_SAMPLER_INTERVAL / SLOW_JOB_LOG_MS still being honoured.
RSpec.describe Diagnostics::MemoryMonitoring do
  it "is off when nothing is configured" do
    expect(described_class.enabled?({})).to be(false)
    expect(described_class.job_monitoring?({})).to be(false)
  end

  it "is enabled by MEMORY_MONITORING_ENABLED" do
    expect(described_class.enabled?({ "MEMORY_MONITORING_ENABLED" => "true" })).to be(true)
    expect(described_class.enabled?({ "MEMORY_MONITORING_ENABLED" => "1" })).to be(true)
  end

  it "is switched off by an explicit false, whatever the legacy variable says" do
    expect(described_class.enabled?({ "MEMORY_MONITORING_ENABLED" => "false",
                                      "RSS_SAMPLER_INTERVAL" => "60" })).to be(false)
  end

  it "keeps the legacy RSS_SAMPLER_INTERVAL working while the new variable is unset" do
    expect(described_class.enabled?({ "RSS_SAMPLER_INTERVAL" => "60" })).to be(true)
    expect(described_class.interval({ "RSS_SAMPLER_INTERVAL" => "30" })).to eq(30)
  end

  it "defaults the interval to 60 seconds and never goes below the floor" do
    expect(described_class.interval({})).to eq(60)
    expect(described_class.interval({ "MEMORY_MONITORING_INTERVAL" => "1" })).to eq(5)
    expect(described_class.interval({ "MEMORY_MONITORING_INTERVAL" => "nonsense" })).to eq(60)
  end

  it "reads the job threshold, falling back to SLOW_JOB_LOG_MS" do
    expect(described_class.job_log_threshold_ms({})).to eq(0)
    expect(described_class.job_log_threshold_ms({ "MEMORY_MONITORING_JOB_LOG_MS" => "1000" })).to eq(1000)
    expect(described_class.job_log_threshold_ms({ "SLOW_JOB_LOG_MS" => "1000" })).to eq(1000)
    expect(described_class.job_log_threshold_ms({ "MEMORY_MONITORING_JOB_LOG_MS" => "off" })).to eq(-1)
  end

  it "keeps job lines on for a dashboard that only sets SLOW_JOB_LOG_MS" do
    expect(described_class.job_monitoring?({ "SLOW_JOB_LOG_MS" => "1000" })).to be(true)
    expect(described_class.job_monitoring?({ "SLOW_JOB_LOG_MS" => "1000",
                                             "MEMORY_MONITORING_ENABLED" => "false" })).to be(false)
    expect(described_class.job_monitoring?({ "MEMORY_MONITORING_ENABLED" => "true",
                                             "MEMORY_MONITORING_JOB_LOG_MS" => "off" })).to be(false)
  end
end
