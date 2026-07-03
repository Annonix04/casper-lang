pub const packages = struct {
    pub const @"src/Console" = struct {
        pub const build_root = "/home/annonix/Desktop/Programming/Zig Projects/Compiler/src/Console";
        pub const build_zig = @import("src/Console");
        pub const deps: []const struct { []const u8, []const u8 } = &.{
        };
    };
    pub const @"src/Lexer" = struct {
        pub const build_root = "/home/annonix/Desktop/Programming/Zig Projects/Compiler/src/Lexer";
        pub const build_zig = @import("src/Lexer");
        pub const deps: []const struct { []const u8, []const u8 } = &.{};
    };
};

pub const root_deps: []const struct { []const u8, []const u8 } = &.{
    .{ "lexer", "src/Lexer" },
    .{ "console", "src/Console" },
};
