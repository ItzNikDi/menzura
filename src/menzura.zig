//! A system and process resource monitoring library for Zig.
//!
//! Provides a platform-independent API for sampling resource usage,
//! with per-platform extensions where the OS exposes them.
//!
//! See the README for full usage, OS support, and extension guides.
const std = @import("std");

comptime {
    switch (@import("builtin").os.tag) {
        .linux => {},
        else => @compileError("menzura: unsupported OS!"),
    }
}

pub const system = @import("system.zig");
pub const process = @import("process.zig");
pub const Sampler = @import("sampler.zig").Sampler;

test {
    std.testing.refAllDecls(@This());
}
