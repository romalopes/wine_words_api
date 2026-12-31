require "rails_helper"
require "stringio"

# Issue #221, phase 7: the readers every other diagnostics class builds on —
# RSS from /proc, the `ps` fallback where /proc does not exist (macOS
# development), the MB conversion and the GC.stat subset. The failures are the
# point of the class: a missing /proc must return nil, never raise.
RSpec.describe Diagnostics::Memory do
  it "reads RSS from /proc when it is available" do
    allow(File).to receive(:read).with("/proc/#{Process.pid}/status")
                               .and_return("Name:\truby\nVmRSS:\t204800 kB\n")

    expect(described_class.rss_kb).to eq(204_800)
  end

  it "falls back to ps when /proc cannot be read" do
    allow(File).to receive(:read).and_raise(Errno::ENOENT)
    # `ps_rss_kb` reads the ps output through a block (`IO.popen(...) { |io| io.read }`).
    allow(IO).to receive(:popen) { |*_args, &block| block.call(StringIO.new("204800\n")) }

    expect(described_class.rss_kb).to eq(204_800)
  end

  it "returns nil instead of raising when neither source answers" do
    allow(File).to receive(:read).and_raise(Errno::ENOENT)
    allow(IO).to receive(:popen).and_raise(StandardError, "ps not found")

    expect(described_class.rss_kb).to be_nil
    expect(described_class.ps_rss_kb(1234)).to be_nil
  end

  it "converts kB to MB and passes nil through" do
    expect(described_class.mb(204_800)).to eq(200.0)
    expect(described_class.mb(nil)).to be_nil
  end

  it "collects the GC counters the reports read" do
    expect(described_class.gc_stats).to include(
      :count, :minor_gc_count, :major_gc_count, :heap_live_slots, :heap_allocated_pages,
      :old_objects, :old_objects_limit, :malloc_increase_bytes, :time_ms
    )
  end

  it "returns an empty hash instead of raising when GC.stat fails" do
    allow(GC).to receive(:stat).and_raise(StandardError, "boom")

    expect(described_class.gc_stats).to eq({})
  end

  it "counts the live threads in this process" do
    expect(described_class.thread_count).to be >= 1
  end
end
