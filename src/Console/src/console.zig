const std = @import("std");
const Io = std.Io;

pub const Console = struct {
    stdout_writer: Io.File.Writer,
    stdin_reader: Io.File.Reader,
    allocator: std.mem.Allocator,
    stdout_buffer: []u8,
    stdin_buffer: []u8,

    pub fn new(io: Io, alloc: std.mem.Allocator) !Console {
        const out_buffer = try alloc.alloc(u8, 1024);
        const in_buffer = try alloc.alloc(u8, 1024);

        return Console {
            .stdout_buffer = out_buffer,
            .stdin_buffer = in_buffer,
            .allocator = alloc,

            .stdout_writer = .init(.stdout(), io, out_buffer),
            .stdin_reader = .init(.stdin(), io, in_buffer)
        };
    }

    pub fn print(self: *Console, comptime fmt_string: []const u8, args: anytype) void {
        const writer = &self.stdout_writer.interface;

        writer.print(fmt_string, args) catch unreachable;
        writer.flush() catch unreachable;
    }

    pub fn println(self: *Console, comptime fmt_string: []const u8, args: anytype) void {
        const writer = &self.stdout_writer.interface;

        writer.print(fmt_string ++ "\n", args) catch unreachable;
        writer.flush() catch unreachable;
    }

    pub fn read(self: *Console) ![]const u8 {
        const reader = &self.stdin_reader.interface;

        const res = try reader.takeDelimiterExclusive('\n');
        return res;
    }
};
