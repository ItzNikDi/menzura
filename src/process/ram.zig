const std = @import("std");
const builtin = @import("builtin");

const impl = switch (builtin.os.tag) {
    .linux => @import("../os/linux/process/ram.zig"),
    else => @compileError("menzura: unsupported OS!"),
};

/// OS-specific RAM fields, sourced from the OS implementation.
pub const Extended = impl.Extended;

/// The error set for RAM sampling operations;
pub const SampleError = impl.SampleError;

/// A single RAM usage snapshot. All values are in bytes.
pub const Stats = struct {
    /// Physical RAM currently mapped and in use by this process.
    rss: u64,
    /// Total virtual address space reserved by this process.
    virtual: u64,
    /// OS-specific extended fields.
    extended: Extended,
};

/// Internal state held by the sampler.
/// RAM sampling is stateless and no delta is required.
pub const SamplerState = struct {};

/// Produces a RAM snapshot by reading the current process memory state.
pub fn sample(_: *SamplerState, io: std.Io) SampleError!Stats {
    return impl.sample(io);
}

test {
    std.testing.refAllDecls(impl);
}
