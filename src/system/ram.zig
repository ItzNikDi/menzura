const std = @import("std");
const builtin = @import("builtin");

const impl = switch (builtin.os.tag) {
    .linux => @import("../os/linux/system/ram.zig"),
    else => @compileError("menzura: unsupported OS!"),
};

/// OS-specific RAM fields, sourced from the OS implementation.
pub const Extended = impl.Extended;

/// The error set for RAM sampling operations.
pub const SampleError = impl.SampleError;

/// A single RAM usage snapshot. All values are in bytes.
pub const Stats = struct {
    /// Total physical RAM available to the OS.
    total: u64,
    /// RAM currently in use, derived as `total - available`.
    /// Accounts for kernel buffers and page cache, should be more accurate
    /// than `total - free`.
    used: u64,
    /// RAM available for new allocations without swapping.
    available: u64,
    /// OS-specific extended fields.
    extended: Extended,
};

/// Internal state held by the sampler.
/// RAM sampling is stateless and no delta is required.
pub const SamplerState = struct {};

/// Produces a RAM snapshot by reading the current system memory state.
pub fn sample(_: *SamplerState, io: std.Io) SampleError!Stats {
    return impl.sample(io);
}

test {
    std.testing.refAllDecls(impl);
}
