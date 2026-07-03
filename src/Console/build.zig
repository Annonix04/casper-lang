// console-pkg/build.zig
const std = @import("std");

pub fn build(b: *std.Build) void {
    // This makes the module available to whoever imports this package
    _ = b.addModule("console", .{
        .root_source_file = b.path("src/console.zig"),
    });
}
