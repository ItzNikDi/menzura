const std = @import("std");
pub const cpu = @import("process/cpu.zig");
pub const ram = @import("process/ram.zig");
const sampler = @import("sampler.zig");

/// A combined snapshot of all supported resources.
/// Each field is an error union => a failure in one resource does not
/// affect the others.
pub const Stats = struct {
    cpu: cpu.SampleError!cpu.Stats,
    ram: ram.SampleError!ram.Stats,
};

/// A sampler for all supported resources, updated in a single call.
/// Prefer this over individual `Sampler(T)` instances unless you need
/// per-resource control over sampling frequency.
pub const Sampler = struct {
    cpu: sampler.Sampler(cpu),
    ram: sampler.Sampler(ram),

    pub fn init() @This() {
        return .{
            .cpu = .{},
            .ram = .{},
        };
    }

    /// Samples all resources independently.
    /// Never returns an error directly as failures are captured per-resource
    /// in the returned `SystemStats`.
    pub fn sample(self: *@This(), io: std.Io) Stats {
        return .{
            .cpu = self.cpu.sample(io),
            .ram = self.ram.sample(io),
        };
    }
};

test {
    std.testing.refAllDecls(@This());
}
