const std = @import("std");
const ram = @import("../../../process/ram.zig");
const parseKb = @import("../helpers.zig").parseKb;
const LinuxSampleError = @import("../error.zig").LinuxSampleError;

pub const Extended = struct {
    /// Peak virtual memory size since process start.
    vm_peak: u64,
    /// Anonymous resident memory (heap, stack).
    rss_anon: u64,
    /// File-backed resident memory (shared libs, mmapped files).
    rss_file: u64,
    /// Memory consumed by page table entries.
    vm_pte: u64,
};

pub const SampleError = error{
    /// /proc/self/status could not be opened.
    SelfStatusNotFound,

    /// The process does not have permissions to read /proc/self/status.
    SelfStatusAccessDenied,
} || LinuxSampleError;

const ProcSelfStatus = struct {
    vm_rss: u64 = 0,
    vm_size: u64 = 0,
    vm_peak: u64 = 0,
    rss_anon: u64 = 0,
    rss_file: u64 = 0,
    vm_pte: u64 = 0,
};

pub fn sample(io: std.Io) SampleError!ram.Stats {
    const file = std.Io.Dir.openFile(
        .cwd(),
        io,
        "/proc/self/status",
        .{ .mode = .read_only },
    ) catch |err| switch (err) {
        error.FileNotFound => return error.SelfStatusNotFound,
        error.AccessDenied => return error.SelfStatusAccessDenied,
        else => return err,
    };
    defer file.close(io);

    var buffer: [512]u8 = undefined;
    var file_reader = file.reader(io, &buffer);
    const reader = &file_reader.interface;

    var status: ProcSelfStatus = .{};

    while (reader.takeDelimiter('\n') catch |err| switch (err) {
        error.StreamTooLong => return error.LineTooLong,
        error.ReadFailed => return file_reader.err.?,
    }) |line| {
        try parseSelfStatusLine(line, &status);
    }

    return .{
        .rss = status.vm_rss * 1024,
        .virtual = status.vm_size * 1024,
        .extended = .{
            .vm_peak = status.vm_peak * 1024,
            .rss_anon = status.rss_anon * 1024,
            .rss_file = status.rss_file * 1024,
            .vm_pte = status.vm_pte * 1024,
        },
    };
}

fn parseSelfStatusLine(line: []const u8, status: *ProcSelfStatus) LinuxSampleError!void {
    const colon = std.mem.findScalar(u8, line, ':') orelse return;
    const key = std.mem.trim(u8, line[0..colon], " ");
    const field: *u64 = if (std.mem.eql(u8, key, "VmRSS"))
        &status.vm_rss
    else if (std.mem.eql(u8, key, "VmSize"))
        &status.vm_size
    else if (std.mem.eql(u8, key, "VmPeak"))
        &status.vm_peak
    else if (std.mem.eql(u8, key, "RssAnon"))
        &status.rss_anon
    else if (std.mem.eql(u8, key, "RssFile"))
        &status.rss_file
    else if (std.mem.eql(u8, key, "VmPTE"))
        &status.vm_pte
    else
        return;

    field.* = try parseKb(line[colon + 1 ..]);
}
