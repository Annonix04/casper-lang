pub const packages = struct {
    pub const Lexer = struct {
        pub const build_root = "/home/annonix/Desktop/Programming/Zig Projects/Compiler/Lexer";
        pub const deps: []const struct { []const u8, []const u8 } = &.{};
    };
};

pub const root_deps: []const struct { []const u8, []const u8 } = &.{
    .{ "lexer", "Lexer" },
};
