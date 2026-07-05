const std = @import("std");
const Lexer = @import("../Lexer/lexer.zig");
const Token = Lexer.Token;
const TokenType = Lexer.Type;

const ParseError = error {
    UnexpectedToken,
    EndOfStream,
};

const Statement = union(enum) {
    decl: Decl,
    expr: Expression,

    const Decl = struct {
        name: []const u8,
        val: Expression,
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

const Parser = struct {
    tokens: []const Token,
    current: usize,
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator, tokens: []const Token) Parser {
        return .{
            .tokens = tokens,
            .current = 0,
            .allocator = allocator,
        };
    }

    pub fn peek(self: Parser) ?Token {
        if (self.current != self.tokens.len) return self.tokens[self.current];

        return null;
    }

    fn advance(self: *Parser) Token {
        const res = self.tokens[self.current];
        self.current += 1;

        return res;
    }

    pub fn consume(self: *Parser, expected: std.meta.Tag(TokenType)) !Token {
        const current = self.peek();

        if (current) |curr| {
            if (std.meta.activeTag(curr) == expected) {
                return self.advance();
            }

            return ParseError.UnexpectedToken;
        }

        return ParseError.EndOfStream;
    }
};
