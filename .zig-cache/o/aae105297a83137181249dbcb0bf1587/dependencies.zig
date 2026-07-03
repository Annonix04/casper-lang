pub const packages = struct {
    pub const @"Lexer/lexer" = struct {
        pub const build_root = "/home/annonix/Desktop/Programming/Zig Projects/Compiler/Lexer/lexer";
        pub const deps: []const struct { []const u8, []const u8 } = &.{};
    };
};

pub const root_deps: []const struct { []const u8, []const u8 } = &.{
    .{ "lexer", "Lexer/lexer" },
};
