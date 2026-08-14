const std = @import("std");
const cpu = @import("../../../process/cpu.zig");
const LinuxSampleError = @import("../error.zig").LinuxSampleError;

pub const Extended = struct {
    /// User mode jiffies accumulated by waited-for children.
    /// Not included in usage_percent, children are separate processes.
    cutime: u64,
    /// Kernel mode jiffies accumulated by waited-for children.
    /// Not included in usage_percent, children are separate processes.
    cstime: u64,
};

pub const SampleError = error{
    /// /proc/self/stat could not be opened.
    SelfStatNotFound,

    /// The process does not have permission to read /proc/self/stat.
    SelfStatAccessDenied,

    /// The cpu line in /proc/self/stat was malformed.
    MalformedCpuLine,
} || LinuxSampleError;

pub fn sample(io: std.Io) SampleError!cpu.Stats {
    const file = std.Io.Dir.openFile(
        .cwd(),
        io,
        "/proc/self/stat",
        .{ .mode = .read_only },
    ) catch |err| switch (err) {
        error.FileNotFound => return error.SelfStatNotFound,
        error.AccessDenied => return error.SelfStatAccessDenied,
        else => return err,
    };
    defer file.close(io);

    var buffer: [512]u8 = undefined;
    var file_reader = file.reader(io, &buffer);
    const reader = &file_reader.interface;

    const line = reader.takeDelimiter('\n') catch |err| switch (err) {
        error.StreamTooLong => return error.LineTooLong,
        error.ReadFailed => return file_reader.err.?,
    } orelse return error.MalformedCpuLine;

    return try parseSelfStatLine(line);
}

pub fn computeUsagePercent(
    previous: cpu.Raw,
    current: cpu.Raw,
    _: ?Extended,
    _: ?Extended,
) f32 {
    const total_delta = current.total -| previous.total;
    if (total_delta == 0) return 0.0;

    const busy_delta = (current.user + current.system) -| (previous.user + previous.system);
    return @as(f32, @floatFromInt(busy_delta)) / @as(f32, @floatFromInt(total_delta)) * 100.0;
}

fn parseSelfStatLine(line: []const u8) SampleError!cpu.Stats {
    const closing_bracket = std.mem.findScalarLast(u8, line, ')') orelse return error.MalformedCpuLine;
    const after_name = line[closing_bracket + 1 ..];

    var it = std.mem.tokenizeScalar(u8, after_name, ' ');

    // fields are 1-indexed in the man page, starting at 3 after the closing bracket,
    // "interesting" ones are 14 (utime), 15 (stime), 16 (cutime) and 17 (cstime)
    // so meaning we skip 11 fields and then parse 4
    for (0..11) |_| _ = it.next() orelse return error.MalformedCpuLine;

    const utime = try nextField(&it);
    const stime = try nextField(&it);
    const cutime = try nextField(&it);
    const cstime = try nextField(&it);

    const total = utime + stime;

    return .{
        .usage_percent = null,
        .raw = .{
            .user = utime,
            .system = stime,
            .total = total,
        },
        .extended = .{
            .cutime = cutime,
            .cstime = cstime,
        },
    };
}

fn nextField(it: *std.mem.TokenIterator(u8, .scalar)) SampleError!u64 {
    const token = it.next() orelse return error.MalformedCpuLine;
    return std.fmt.parseInt(u64, token, 10) catch |err| switch (err) {
        error.InvalidCharacter => return error.InvalidValue,
        error.Overflow => return error.ValueOverflow,
    };
}
