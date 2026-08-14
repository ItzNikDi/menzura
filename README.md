# menzura

A system and process resource monitoring library for Zig.

Abstracts over OS-specific resource reporting and exposes clean,
typed snapshots of the usage. Per-resource error handling => a failure in one does not affect the others.

> **Status:** v0 - core API is functional but unstable.
> Just like the language itself, expect breaking changes before v1.

## Installation

1. Add `menzura` as a dependency in `build.zig.zon`:

```shell
zig fetch --save "git+https://github.com/ItzNikDi/menzura.git#main"
```

2. In `build.zig`, add the `menzura` module as a dependency:

```zig
const menzura = b.dependency("menzura", .{
    .target = target,
    .optimize = optimize,
});

exe.root_module.addImport("menzura", menzura.module("menzura"));
```

## Quick start

```zig
const menzura = @import("menzura");

pub fn main(init: std.process.Init) !void {
    const io = init.io;

    var sampler = menzura.process.Sampler.init();

    // on the first sample, cpu.usage_percent is null because no previous snapshot exists yet
    _ = sampler.sample(io);

    const stats = sampler.sample(io);

    // either safely handle the error:
    if (stats.cpu) |cpu| {
        std.debug.print("CPU: {?d}%\n", .{cpu.usage_percent});
    } else |err| {
        std.debug.print("CPU sampling failed: {}\n", .{err});
    }

    // or unwrap it:
    const ram = try stats.ram;
    std.debug.print("RSS: {} bytes\n", .{ram.rss});
}
```

## Namespaces

| Namespace         | Description                                       |
| ----------------- | ------------------------------------------------- |
| `menzura.process` | Stats for the current process (`/proc/self`)      |
| `menzura.system`  | System-wide stats (`/proc/stat`, `/proc/meminfo`) |
| `menzura.Sampler` | Generic single-resource sampler (advanced use)    |

Each namespace exposes a `Sampler` with `init()`, `sample(std.Io)`
and a `Stats` struct with per-resource error unions.

## Resources

### CPU

```zig
const cpu = try stats.cpu;

cpu.usage_percent  // ?f32; null on first sample
cpu.raw.user       // u64; jiffies in user mode
cpu.raw.system     // u64; jiffies in kernel mode
cpu.raw.total      // u64; total jiffies
cpu.extended       // OS-specific; see below
```

### RAM (process)

```zig
const ram = try stats.ram;

ram.rss            // u64; resident set size in bytes
ram.virtual        // u64; virtual memory size in bytes
ram.extended       // OS-specific; see below
```

### RAM (system)

```zig
ram.total          // u64; total physical RAM in bytes
ram.used           // u64; in-use RAM in bytes (total - available)
ram.available      // u64; available for allocation without swapping
ram.extended       // OS-specific; see below
```

---

## OS extensions

Fields only available on specific OS, accessed via `.extended`.

### Linux: process CPU

| Field    | Type  | Description                                       |
| -------- | ----- | ------------------------------------------------- |
| `cutime` | `u64` | User jiffies accumulated by waited-for children   |
| `cstime` | `u64` | Kernel jiffies accumulated by waited-for children |

### Linux: process RAM

| Field      | Type  | Description                            |
| ---------- | ----- | -------------------------------------- |
| `vm_peak`  | `u64` | Peak virtual memory size in bytes      |
| `rss_anon` | `u64` | Anonymous RSS (heap, stack) in bytes   |
| `rss_file` | `u64` | File-backed RSS (shared libs) in bytes |
| `vm_pte`   | `u64` | Page table entry memory in bytes       |

### Linux: system CPU

| Field     | Type   | Description                                          |
| --------- | ------ | ---------------------------------------------------- |
| `nice`    | `u64`  | Jiffies in user mode with low priority               |
| `iowait`  | `?u64` | Jiffies waiting on I/O (not all kernels expose this) |
| `irq`     | `u64`  | Jiffies servicing hardware interrupts                |
| `softirq` | `u64`  | Jiffies servicing software interrupts                |
| `steal`   | `u64`  | Jiffies stolen by the hypervisor                     |
| `guest`   | `u64`  | Jiffies running a virtual CPU                        |

### Linux: system RAM

| Field        | Type  | Description                   |
| ------------ | ----- | ----------------------------- |
| `buffers`    | `u64` | Kernel buffer memory in bytes |
| `cached`     | `u64` | Page cache in bytes           |
| `swap_total` | `u64` | Total swap space in bytes     |
| `swap_used`  | `u64` | Used swap space in bytes      |

## Adding a resource

A compliant resource must declare:

```zig
pub const Stats = struct { ... };
pub const SamplerState = struct { ... }; // may be empty
pub fn sample(state: *SamplerState, io: std.Io) SampleError!Stats { ... }
```

Pass it to `menzura.Sampler(YourResource)` and it will be validated at compile time.

---

## Supported OS

| OS      | Status    |
| ------- | --------- |
| Linux   | Supported |
| Windows | Planned   |

Compiling on an unsupported OS produces a compile error.
