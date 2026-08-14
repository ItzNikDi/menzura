const std = @import("std");

/// Validates that a resource type satisfies the menzura resource contract at compile time.
/// A compliant resource must declare:
/// - `Stats`: the output struct returned by `sample()`
/// - `SamplerState`: internal state persisted between samples (may be empty)
/// - `sample(state, io)`: the sampling entry point
fn validateResource(comptime T: type) void {
    const err = "menzura: resource type '" ++ @typeName(T) ++ "' ";

    if (!@hasDecl(T, "Stats"))
        @compileError(err ++ "must declare 'Stats'");
    if (!@hasDecl(T, "SamplerState"))
        @compileError(err ++ "must declare 'SamplerState'");
    if (!@hasDecl(T, "sample"))
        @compileError(err ++ "must declare 'sample(state, io)'");
}

/// A generic sampler for a single resource type.
///
/// `Resource` must satisfy the resource contract checked by `validateResource`.
/// Holds the `SamplerState` internally, callers only interact with `sample()`.
///
/// Example usage:
/// ```
/// var cpu_sampler = menzura.system.Sampler{};
/// const stats = try cpu_sampler.sample(io);
/// ```
pub fn Sampler(comptime Resource: type) type {
    validateResource(Resource);

    return struct {
        state: Resource.SamplerState = .{},

        pub fn sample(self: *@This(), io: std.Io) !Resource.Stats {
            return Resource.sample(&self.state, io);
        }
    };
}
