const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const menzura_mod = b.addModule("menzura", .{
        .root_source_file = b.path("src/menzura.zig"),
        .target = target,
        .optimize = optimize,
    });

    const menzura_tests = b.addTest(.{
        .root_module = menzura_mod,
    });

    const run_tests = b.addRunArtifact(menzura_tests);
    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_tests.step);
}
