const std = @import("std");
const LinuxSampleError = @import("error.zig").LinuxSampleError;

pub fn parseKb(raw: []const u8) LinuxSampleError!u64 {
    const trimmed = std.mem.trim(u8, raw, " \tkB\n\r");
    return std.fmt.parseInt(u64, trimmed, 10) catch |err| switch (err) {
        error.InvalidCharacter => return error.InvalidValue,
        error.Overflow => return error.ValueOverflow,
    };
}

test "parseKb: typical meminfo value" {
    try std.testing.expectEqual(@as(u64, 16384000), try parseKb("       16384000 kB"));
}

test "parseKb: zero value" {
    try std.testing.expectEqual(@as(u64, 0), try parseKb("              0 kB"));
}

test "parseKb: missing kB unit is valid" {
    try std.testing.expectEqual(@as(u64, 1024), try parseKb("  1024"));
}

test "parseKb: tab-separated" {
    try std.testing.expectEqual(@as(u64, 512), try parseKb("\t512 kB\n"));
}

test "parseKb: non-numeric returns InvalidProcValue" {
    try std.testing.expectError(LinuxSampleError.InvalidValue, parseKb("  abc kB"));
}

test "parseKb: empty string returns InvalidProcValue" {
    try std.testing.expectError(LinuxSampleError.InvalidValue, parseKb(""));
}

test "parseKb: overflow returns ProcValueOverflow" {
    try std.testing.expectError(LinuxSampleError.ValueOverflow, parseKb("  99999999999999999999999 kB"));
}
