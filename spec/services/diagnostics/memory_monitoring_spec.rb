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

  # Issue #221, phase 5: request instrumentation settings — rate (0..1, default
  # 5%) and the slow-request threshold, both under the same master switch.
  it "builds the request monitoring settings from the environment" do
    config = described_class.request_monitoring({ "MEMORY_MONITORING_ENABLED" => "true" })

    expect(config).to be_enabled
    expect(config.rate).to eq(0.05)
    expect(config.slow_ms).to eq(1000)
  end

  it "turns request lines off when the master switch is off or the rate is off" do
    expect(described_class.request_monitoring({})).not_to be_enabled
    expect(described_class.request_monitoring({ "MEMORY_MONITORING_ENABLED" => "true",
                                                "MEMORY_MONITORING_REQUEST_RATE" => "off" })).not_to be_enabled
  end

  it "clamps the request rate and falls back to the default on nonsense" do
    expect(described_class.request_rate({ "MEMORY_MONITORING_REQUEST_RATE" => "5" })).to eq(1.0)
    expect(described_class.request_rate({ "MEMORY_MONITORING_REQUEST_RATE" => "-1" })).to eq(0.0)
    expect(described_class.request_rate({ "MEMORY_MONITORING_REQUEST_RATE" => "nonsense" })).to eq(0.05)
    expect(described_class.request_rate({ "MEMORY_MONITORING_REQUEST_RATE" => "0" })).to eq(0.0)
  end

  it "reads the slow-request threshold, with off and negative values disabling it" do
    expect(described_class.request_slow_ms({})).to eq(1000)
    expect(described_class.request_slow_ms({ "MEMORY_MONITORING_REQUEST_SLOW_MS" => "250" })).to eq(250)
    expect(described_class.request_slow_ms({ "MEMORY_MONITORING_REQUEST_SLOW_MS" => "0" })).to eq(0)
    expect(described_class.request_slow_ms({ "MEMORY_MONITORING_REQUEST_SLOW_MS" => "off" })).to be_nil
    expect(described_class.request_slow_ms({ "MEMORY_MONITORING_REQUEST_SLOW_MS" => "-5" })).to be_nil
    # a typo must not silently become 0 (= log every request)
    expect(described_class.request_slow_ms({ "MEMORY_MONITORING_REQUEST_SLOW_MS" => "nonsense" })).to eq(1000)
  end

  it "decides which requests are written: sample, slow, or failed" do
    sampled = described_class::RequestConfig.new(rate: 1.0, slow_ms: 60_000, enabled: true)
    unsampled = described_class::RequestConfig.new(rate: 0.0, slow_ms: 60_000, enabled: true)

    expect(sampled.log?(duration_ms: 5.0, status: 200)).to be(true)
    expect(unsampled.log?(duration_ms: 5.0, status: 200)).to be(false)
    expect(unsampled.log?(duration_ms: 5.0, status: 503)).to be(true)
    expect(unsampled.log?(duration_ms: 5.0, status: nil, failed: true)).to be(true)
    expect(described_class::RequestConfig.new(rate: 0.0, slow_ms: 100, enabled: true)
             .log?(duration_ms: 100.0, status: 200)).to be(true)
    expect(described_class::RequestConfig.new(rate: 0.0, slow_ms: nil, enabled: true)
             .log?(duration_ms: 600_000, status: 200)).to be(false)
  end
end
