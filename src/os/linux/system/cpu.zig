const std = @import("std");
const cpu = @import("../../../system/cpu.zig");
const LinuxSampleError = @import("../error.zig").LinuxSampleError;

pub const Extended = struct {
    nice: u64,
    /// Not all kernel configurations expose iowait meaningfully.
    iowait: ?u64,
    irq: u64,
    softirq: u64,
    steal: u64,
    guest: u64,
    guest_nice: u64,
};

pub const SampleError = error{
    /// /proc/stat could not be opened. The process may lack permissions, or the kernel does not expose the file.
    StatNotFound,

    /// The process does not have permission to read /proc/stat.
    StatAccessDenied,

    /// The cpu line in /proc/stat was not found or is malformed.
    MalformedCpuLine,
} || LinuxSampleError;

pub fn sample(io: std.Io) SampleError!cpu.Stats {
    const file = std.Io.Dir.openFile(
        .cwd(),
        io,
        "/proc/stat",
        .{ .mode = .read_only },
    ) catch |err| switch (err) {
        error.FileNotFound => return error.StatNotFound,
        error.AccessDenied => return error.StatAccessDenied,
        else => return err,
    };
    defer file.close(io);

    var buffer: [512]u8 = undefined;
    var file_reader = file.reader(io, &buffer);
    const reader = &file_reader.interface;

    while (reader.takeDelimiter('\n') catch |err| switch (err) {
        error.StreamTooLong => return error.LineTooLong,
        error.ReadFailed => return file_reader.err.?,
    }) |line| {
        if (!std.mem.startsWith(u8, line, "cpu ")) continue;

        return try parseCpuLine(line);
    }

    return error.MalformedCpuLine;
}

pub fn computeUsagePercent(
    previous: cpu.Raw,
    current: cpu.Raw,
    previous_extended: Extended,
    current_extended: Extended,
) f32 {
    const total_delta = current.total -| previous.total;
    if (total_delta == 0) return 0.0;

    const idle_delta = blk: {
        const base = current.idle -| previous.idle;
        if (current_extended.iowait != null and previous_extended.iowait != null) {
            break :blk base + (current_extended.iowait.? -| previous_extended.iowait.?);
        }
        break :blk base;
    };

    const busy_delta = total_delta -| idle_delta;
    return @as(f32, @floatFromInt(busy_delta)) / @as(f32, @floatFromInt(total_delta)) * 100.0;
}

fn parseCpuLine(line: []const u8) SampleError!cpu.Stats {
    var it = std.mem.tokenizeScalar(u8, line[4..], ' ');

    const user = try nextField(&it);
    const nice = try nextField(&it);
    const system = try nextField(&it);
    const idle = try nextField(&it);
    const iowait_raw = try nextField(&it);
    const irq = try nextField(&it);
    const softirq = try nextField(&it);
    const steal = try nextField(&it);
    const guest = try nextField(&it);
    const guest_nice = try nextField(&it);

    const total = user + nice + system + idle + iowait_raw + irq + softirq + steal;

    return .{
        .usage_percent = null,
        .raw = .{
            .user = user,
            .system = system,
            .idle = idle,
            .total = total,
        },
        .extended = .{
            .nice = nice,
            .iowait = iowait_raw,
            .irq = irq,
            .softirq = softirq,
            .steal = steal,
            .guest = guest,
            .guest_nice = guest_nice,
        },
    };
}

fn nextField(it: *std.mem.TokenIterator(u8, .scalar)) SampleError!u64 {
    const token = it.next() orelse return error.MalformedCpuLine;
    return std.fmt.parseInt(u64, token, 10) catch |err| switch (err) {
        error.InvalidCharacter => error.InvalidValue,
        error.Overflow => error.ValueOverflow,
    };
}

test "parseCpuLine: typical line" {
    const line = "cpu  4705 356 584 3699 23 246 182 10 5 2";
    const result = try parseCpuLine(line);

    try std.testing.expectEqual(@as(u64, 4705), result.raw.user);
    try std.testing.expectEqual(@as(u64, 584), result.raw.system);
    try std.testing.expectEqual(@as(u64, 3699), result.raw.idle);
    // total = user+nice+system+idle+iowait+irq+softirq+steal, guest excluded
    try std.testing.expectEqual(@as(u64, 4705 + 356 + 584 + 3699 + 23 + 246 + 182 + 10), result.raw.total);
    try std.testing.expectEqual(@as(?f32, null), result.usage_percent);
}

test "parseCpuLine: extended fields" {
    const line = "cpu  4705 356 584 3699 23 246 182 10 5 2";
    const result = try parseCpuLine(line);

    try std.testing.expectEqual(@as(u64, 356), result.extended.nice);
    try std.testing.expectEqual(@as(?u64, 23), result.extended.iowait);
    try std.testing.expectEqual(@as(u64, 246), result.extended.irq);
    try std.testing.expectEqual(@as(u64, 182), result.extended.softirq);
    try std.testing.expectEqual(@as(u64, 10), result.extended.steal);
    try std.testing.expectEqual(@as(u64, 5), result.extended.guest);
    try std.testing.expectEqual(@as(u64, 2), result.extended.guest_nice);
}

test "parseCpuLine: all zero counters" {
    const line = "cpu  0 0 0 0 0 0 0 0 0 0";
    const result = try parseCpuLine(line);

    try std.testing.expectEqual(@as(u64, 0), result.raw.total);
    try std.testing.expectEqual(@as(u64, 0), result.raw.idle);
}

test "parseCpuLine: missing fields returns MalformedCpuLine" {
    const line = "cpu  4705 356 584";
    try std.testing.expectError(SampleError.MalformedCpuLine, parseCpuLine(line));
}

test "parseCpuLine: non-numeric field returns InvalidValue" {
    const line = "cpu  4705 356 abc 3699 23 246 182 10 5 2";
    try std.testing.expectError(SampleError.InvalidValue, parseCpuLine(line));
}

test "parseCpuLine: overflow field returns ValueOverflow" {
    const line = "cpu  99999999999999999999 356 584 3699 23 246 182 10 5 2";
    try std.testing.expectError(SampleError.ValueOverflow, parseCpuLine(line));
}

test "computeUsagePercent: zero total delta returns 0.0" {
    const prev: cpu.Raw = .{ .user = 100, .system = 50, .idle = 200, .total = 350 };
    const curr = prev; // identical snapshot
    const ext: Extended = .{
        .nice = 0,
        .iowait = 0,
        .irq = 0,
        .softirq = 0,
        .steal = 0,
        .guest = 0,
        .guest_nice = 0,
    };

    try std.testing.expectEqual(@as(f32, 0.0), computeUsagePercent(prev, curr, ext, ext));
}

test "computeUsagePercent: fully idle" {
    const prev: cpu.Raw = .{ .user = 0, .system = 0, .idle = 0, .total = 0 };
    const curr: cpu.Raw = .{ .user = 0, .system = 0, .idle = 100, .total = 100 };
    const ext: Extended = .{
        .nice = 0,
        .iowait = 0,
        .irq = 0,
        .softirq = 0,
        .steal = 0,
        .guest = 0,
        .guest_nice = 0,
    };

    try std.testing.expectEqual(@as(f32, 0.0), computeUsagePercent(prev, curr, ext, ext));
}

test "computeUsagePercent: fully busy" {
    const prev: cpu.Raw = .{ .user = 0, .system = 0, .idle = 0, .total = 0 };
    const curr: cpu.Raw = .{ .user = 100, .system = 0, .idle = 0, .total = 100 };
    const ext: Extended = .{
        .nice = 0,
        .iowait = null,
        .irq = 0,
        .softirq = 0,
        .steal = 0,
        .guest = 0,
        .guest_nice = 0,
    };

    try std.testing.expectEqual(@as(f32, 100.0), computeUsagePercent(prev, curr, ext, ext));
}

test "computeUsagePercent: iowait branch increases idle" {
    const prev: cpu.Raw = .{ .user = 0, .system = 0, .idle = 0, .total = 0 };
    const curr: cpu.Raw = .{ .user = 50, .system = 0, .idle = 30, .total = 100 };
    const prev_ext: Extended = .{
        .nice = 0,
        .iowait = 0,
        .irq = 0,
        .softirq = 0,
        .steal = 0,
        .guest = 0,
        .guest_nice = 0,
    };
    const curr_ext: Extended = .{
        .nice = 0,
        .iowait = 20,
        .irq = 0, // 20 jiffies in iowait
        .softirq = 0,
        .steal = 0,
        .guest = 0,
        .guest_nice = 0,
    };

    // idle_delta = 30 + 20 = 50, busy_delta = 50, percent = 50%
    try std.testing.expectEqual(@as(f32, 50.0), computeUsagePercent(prev, curr, prev_ext, curr_ext));
}

test "computeUsagePercent: iowait null falls back to simple formula" {
    const prev: cpu.Raw = .{ .user = 0, .system = 0, .idle = 0, .total = 0 };
    const curr: cpu.Raw = .{ .user = 50, .system = 0, .idle = 30, .total = 100 };
    const ext: Extended = .{
        .nice = 0,
        .iowait = null,
        .irq = 0,
        .softirq = 0,
        .steal = 0,
        .guest = 0,
        .guest_nice = 0,
    };

    // idle_delta = 30 only, busy_delta = 70, percent = 70%
    try std.testing.expectEqual(@as(f32, 70.0), computeUsagePercent(prev, curr, ext, ext));
}
