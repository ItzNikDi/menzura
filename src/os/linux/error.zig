const std = @import("std");

// A generic sample error set, includes low-level I/O errors.
pub const LinuxSampleError = error{
    /// A line exceeded the read buffer.
    /// This should never happen under normal kernel behaviour.
    LineTooLong,

    /// A value field could not be parsed as an integer.
    /// Indicates unexpected kernel output format.
    InvalidValue,

    /// An integer field overflowed a u64.
    /// This should never happen under normal kernel behaviour.
    ValueOverflow,
} || std.Io.File.OpenError || std.Io.File.Reader.Error;
