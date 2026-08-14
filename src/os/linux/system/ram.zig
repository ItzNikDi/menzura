const std = @import("std");
const ram = @import("../../../system/ram.zig");
const helpers = @import("../helpers.zig");
const parseKb = helpers.parseKb;
const LinuxSampleError = @import("../error.zig").LinuxSampleError;

pub const Extended = struct {
    buffers: u64,
    cached: u64,
    swap_total: u64,
    swap_used: u64,
};

pub const SampleError = error{
    /// /proc/meminfo could not be opened. The process may lack permissions, or the kernel does not expose the file.
    MemInfoNotFound,

    /// The process does not have permission to read /proc/meminfo.
    MemInfoAccessDenied,
} || LinuxSampleError;

const ProcMemInfo = struct {
    mem_total: u64 = 0,
    mem_available: u64 = 0,
    buffers: u64 = 0,
    cached: u64 = 0,
    swap_total: u64 = 0,
    swap_free: u64 = 0,
};

pub fn sample(io: std.Io) SampleError!ram.Stats {
    const file = std.Io.Dir.openFile(
        .cwd(),
        io,
        "/proc/meminfo",
        .{ .mode = .read_only },
    ) catch |err| switch (err) {
        error.FileNotFound => return error.MemInfoNotFound,
        error.AccessDenied => return error.MemInfoAccessDenied,
        else => return err,
    };
    defer file.close(io);

    var buffer: [512]u8 = undefined;
    var file_reader = file.reader(io, &buffer);
    const reader = &file_reader.interface;

    var info: ProcMemInfo = .{};

    while (reader.takeDelimiter('\n') catch |err| switch (err) {
        error.StreamTooLong => return error.LineTooLong,
        error.ReadFailed => return file_reader.err.?,
    }) |line| {
        try parseMemInfoLine(line, &info);
    }

    const used = info.mem_total -| info.mem_available;
    const swap_used = info.swap_total -| info.swap_free;

    return .{
        .total = info.mem_total * 1024,
        .used = used * 1024,
        .available = info.mem_available * 1024,
        .extended = .{
            .buffers = info.buffers * 1024,
            .cached = info.cached * 1024,
            .swap_total = info.swap_total * 1024,
            .swap_used = swap_used * 1024,
        },
    };
}

fn parseMemInfoLine(line: []const u8, info: *ProcMemInfo) LinuxSampleError!void {
    const colon = std.mem.findScalar(u8, line, ':') orelse return;

    const key = std.mem.trim(u8, line[0..colon], " ");
    const field: *u64 = if (std.mem.eql(u8, key, "MemTotal"))
        &info.mem_total
    else if (std.mem.eql(u8, key, "MemAvailable"))
        &info.mem_available
    else if (std.mem.eql(u8, key, "Buffers"))
        &info.buffers
    else if (std.mem.eql(u8, key, "Cached"))
        &info.cached
    else if (std.mem.eql(u8, key, "SwapTotal"))
        &info.swap_total
    else if (std.mem.eql(u8, key, "SwapFree"))
        &info.swap_free
    else
        return;

    field.* = try parseKb(line[colon + 1 ..]);
}

test "parseMemInfoLine: MemTotal sets only mem_total" {
    var info: ProcMemInfo = .{};
    try parseMemInfoLine("MemTotal:       16384000 kB", &info);
    try std.testing.expectEqual(@as(u64, 16384000), info.mem_total);
    // no other field should have been touched
    try std.testing.expectEqual(@as(u64, 0), info.mem_available);
    try std.testing.expectEqual(@as(u64, 0), info.buffers);
}

test "parseMemInfoLine: MemAvailable" {
    var info: ProcMemInfo = .{};
    try parseMemInfoLine("MemAvailable:    8192000 kB", &info);
    try std.testing.expectEqual(@as(u64, 8192000), info.mem_available);
}

test "parseMemInfoLine: Buffers" {
    var info: ProcMemInfo = .{};
    try parseMemInfoLine("Buffers:          211756 kB", &info);
    try std.testing.expectEqual(@as(u64, 211756), info.buffers);
}

test "parseMemInfoLine: Cached" {
    var info: ProcMemInfo = .{};
    try parseMemInfoLine("Cached:          1071092 kB", &info);
    try std.testing.expectEqual(@as(u64, 1071092), info.cached);
}

test "parseMemInfoLine: SwapTotal" {
    var info: ProcMemInfo = .{};
    try parseMemInfoLine("SwapTotal:       4194296 kB", &info);
    try std.testing.expectEqual(@as(u64, 4194296), info.swap_total);
}

test "parseMemInfoLine: SwapFree" {
    var info: ProcMemInfo = .{};
    try parseMemInfoLine("SwapFree:        4194296 kB", &info);
    try std.testing.expectEqual(@as(u64, 4194296), info.swap_free);
}

test "parseMemInfoLine: no colon returns without mutation or error" {
    var info: ProcMemInfo = .{};
    try parseMemInfoLine("this line has no colon", &info);
    try std.testing.expectEqual(ProcMemInfo{}, info);
}

test "parseMemInfoLine: unrecognised key returns without mutation or error" {
    var info: ProcMemInfo = .{};
    try parseMemInfoLine("UnknownField:    1234 kB", &info);
    try std.testing.expectEqual(ProcMemInfo{}, info);
}

test "parseMemInfoLine: invalid value returns InvalidValue" {
    var info: ProcMemInfo = .{};
    try std.testing.expectError(error.InvalidValue, parseMemInfoLine("MemTotal: abc kB", &info));
}

test "parseMemInfoLine: overflow returns ValueOverflow" {
    var info: ProcMemInfo = .{};
    try std.testing.expectError(error.ValueOverflow, parseMemInfoLine("MemTotal: 99999999999999999999 kB", &info));
}

test {
    std.testing.refAllDecls(helpers);
}
