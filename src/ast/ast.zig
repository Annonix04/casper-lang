const std = @import("std");
const Token = @import("../Lexer/lexer.zig").Token;

const Statement = union(enum) {
    decl: *Decl,
    expr: Expression,

    const Decl = struct {
        name: []const u8,
        val: []const u8,
        constant: bool
    };
};

const Expression = union(enum) {
    lit: []const u8,
    ident: []const u8,
    bin: *Binary,

    const Binary = struct {
        left: Expression,
        right: Expression,
        op: Token,
    };
};
