const std = @import("std");
const builtin = @import("builtin");

const impl = switch (builtin.os.tag) {
    .linux => @import("../os/linux/system/cpu.zig"),
    else => @compileError("menzura: unsupported OS!"),
};

/// OS-specific CPU fields, sourced from the OS implementation.
pub const Extended = impl.Extended;

/// The error set for CPU sampling operations.
pub const SampleError = impl.SampleError;

/// Raw CPU time counters in jiffies, as reported by the OS.
/// Use two consecutive snapshots to derive meaningful percentages.
pub const Raw = struct {
    /// Jiffies spent in user mode.
    user: u64,
    /// Jiffies spent in kernel mode.
    system: u64,
    /// Jiffies spent idle.
    idle: u64,
    /// Sum of all tracked counter categories, excluding guest time
    /// (which is already accounted for in user time by the kernel).
    total: u64,
};

/// A single CPU usage snapshot.
pub const Stats = struct {
    /// Percentage of CPU time spent non-idle since the previous sample.
    /// Null on the first sample, since no delta exists yet.
    usage_percent: ?f32,
    /// Raw jiffie counters for this snapshot.
    raw: Raw,
    /// OS-specific extended fields.
    extended: Extended,
};

/// Internal state held by `sampler.Sampler(cpu)` between calls.
/// Not intended for direct use.
pub const SamplerState = struct {
    previous: ?Raw = null,
    previous_extended: ?Extended = null,
};

/// Produces a CPU snapshot, computing `usage_percent` as a delta
/// against the previous call's raw counters held in `state`.
pub fn sample(state: *SamplerState, io: std.Io) SampleError!Stats {
    var stats = try impl.sample(io);

    stats.usage_percent = if (state.previous) |prev|
        impl.computeUsagePercent(
            prev,
            stats.raw,
            state.previous_extended.?,
            stats.extended,
        )
    else
        null;

    state.previous = stats.raw;
    state.previous_extended = stats.extended;

    return stats;
}

test {
    std.testing.refAllDecls(impl);
}
