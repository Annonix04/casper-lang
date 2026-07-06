//!This module exposes types and functions 
//!for Lexographical Analysis of Casper-lang
const std = @import("std");
const Io = std.Io;

const ArrayList = std.ArrayList(Token);

///Errors produced during tokenization
pub const TokenError = error {
    InvalidToken,
    FailedToRead,
    UnterminatedString,
};

pub const SyntaxError = error {
    UnclosedBlock,
    MissingSemicolon,
    MismatchedEnclosingDelimiter,
};

///Type variants for a given Token
pub const Type = enum {
    Num,
    String,
    Format,

    LeftParen,
    RightParen,
    LeftBrace,
    RightBrace,
    LeftBracket,
    RightBracket,
    
    Less,
    Greater,
    LessEqual,
    GreaterEqual,
    Equal,
    NotEqual,

    Assign,

    Colon,
    Semi,
    Dot,
    Comma,
    Slash,
    BackSlash,
    DoubleQuote,
    SingleQuote,

    Plus,
    Minus,
    Star,
    PlusEqual,
    MinusEqual,
    StarEqual,
    SlashEqual,
    Mod,
    ModEqual,
    Ampersand,
    Pipe,
    Caret,

    Bang,
    At,
    Hash,

    Ident,
    Reserved,

    Comment,

    Newline,
    Whitespace,
};

///Reserved keywords not usable as Identifiers in 
///Casper-lang
pub const Keyword = enum {
    Var,
    Proc,
    Ret,

    Int,
    Float,
    String,
    Bool,

    If,
    Else,
    While,
    For,

    Break,
    Continue,

    True,
    False,

    Null,
};

///The Token struct to hold meta-data belonging to 
///an individual Token
pub const Token = struct {
    tok_type: Type,
    val: []u8,
    line: usize,
    char: usize,

    pub fn get_keyword_from_reserved(self: Token) ?Keyword {
        const val = normalize_val(self.val) orelse self.val;

        return std.meta.stringToEnum(Keyword, val);
    }

    pub fn is_type(self: Token, t: Type) bool {
        return self.tok_type == t;
    }
};

fn normalize_val(string: []u8) ?[]u8 {
    if (string.len < 1) return null;

    const allocator = std.heap.page_allocator;

    var capital = true;
    var res: std.ArrayList(u8) = .empty;
    for (string) |c| {
        if (std.ascii.isUpper(c)) return null;
        if (capital) {
            res.append(allocator, std.ascii.toUpper(c)) catch unreachable;
            capital = false;
        } else {
            res.append(allocator, std.ascii.toLower(c)) catch unreachable;
        }
    }

    return res.items;
}

///Examine the source code in file_name.cas and assign
///tokens to a list, returning the list
pub fn tokenize(diag: anytype, file_name: []const u8, io: Io, allocator: std.mem.Allocator) !ArrayList {
    const file = Io.Dir.cwd().openFile(io, file_name, .{}) catch return TokenError.FailedToRead;
    defer file.close(io);

    const file_buffer: []u8 = allocator.alloc(u8, 1024) catch unreachable;
    var file_reader = file.reader(io, file_buffer);
    const reader = &file_reader.interface;

    var tokens: ArrayList = .empty;
    var line_number: usize = 1;

    while (true) {
        const line = reader.takeDelimiterInclusive('\n') catch |err| {
            if (err == error.EndOfStream) break;
            diag.* = .{
                .line = line_number,
                .char = 0,
                .msg = "EOF not found"
            };
            return TokenError.FailedToRead;
        };

        var char_number: usize = 1;

        //Token construction
        var index: usize = 0;
        while (index < line.len) {
            const token_tuple: struct {Type, usize} = switch(line[index]) {
                '0'...'9' => consume_num(line, index + 1),
                'a'...'z', 'A'...'Z', '_' => consume_ident(line, index + 1),
                '"' => consume_string(line, index + 1) catch |err| {
                    diag.* = .{
                        .line = line_number,
                        .char = char_number,
                        .msg = if (err == TokenError.UnterminatedString) "Unterminated string literal" else "Unknown error when parsing string token"
                    };
                    return err;
                },
                '=' => consume_equal(line, index + 1),
                '<' => consume_less(line, index + 1),
                '>' => consume_greater(line, index + 1),
                '!' => consume_bang(line, index + 1),
                '+' => consume_plus(line, index + 1),
                '-' => consume_minus(line, index + 1),
                '*' => consume_star(line, index + 1),
                '/' => consume_slash(line, index + 1),
                '%' => consume_mod(line, index + 1),
                '#' => .{ Type.Hash, index + 1 },
                '$' => .{ Type.Format, index + 1 },
                ' ' => .{ Type.Whitespace, index + 1 },
                '\t' => .{ Type.Whitespace, index + 1 },
                '\n' => .{ Type.Newline, index + 1 },
                '.' => .{ Type.Dot, index + 1 },
                '(' => .{ Type.LeftParen, index + 1 },
                ')' => .{ Type.RightParen, index + 1 },
                '{' => .{ Type.LeftBrace, index + 1 },
                '}' => .{ Type.RightBrace, index + 1 },
                '[' => .{ Type.RightBracket, index + 1 },
                ']' => .{ Type.LeftBracket, index + 1 },
                '@' => .{ Type.At, index + 1 },
                ',' => .{ Type.Comma, index + 1 },
                ';' => .{ Type.Semi, index + 1 },
                ':' => .{ Type.Colon, index + 1 },
                else => .{ Type.Whitespace, index + 1 }
            };

            var res = Token {
                .tok_type = token_tuple.@"0",
                .val = line[index..token_tuple.@"1"],
                .line = line_number,
                .char = char_number
            };
            if (res.tok_type == .Num) {
                const output = try allocator.alloc(u8, std.mem.replacementSize(u8, res.val, "_", ""));
                _ = std.mem.replace(u8, res.val, "_", "", output);
            }

            if (res.get_keyword_from_reserved()) |_| {
                res.tok_type = .Reserved;
            }

            try tokens.append(allocator, res);

            index = token_tuple.@"1";
            char_number = index + 1;
        }
        line_number += 1;
    }
    
    try parse_syntax(diag, tokens.items);
    return tokens;
}

fn consume_num(line: []const u8, index: usize) struct {Type, usize} {
    return switch(line[index]) {
        '0'...'9', '_' => consume_num(line, index + 1),
        '.' => consume_float(line, index + 1),
        else => .{ Type.Num, index }
    };
}

fn consume_float(line: []const u8, index: usize) struct {Type, usize} {
    return switch(line[index]) {
        '0'...'9', '_' => consume_float(line, index + 1),
        else => .{ Type.Num, index }
    };
}

fn consume_ident(line: []const u8, index: usize) struct {Type, usize} {
    return switch(line[index]) {
        'a'...'z', 'A'...'Z', '0'...'9', '_' => consume_ident(line, index + 1),
        else => .{ Type.Ident, index }
    }; 
}

fn consume_slash(line: []const u8, index: usize) struct {Type, usize} {
    return switch(line[index]) {
        '/' => consume_comment(line, index + 1),
        '=' => .{ Type.SlashEqual, index + 1 },
        else => .{ Type.Slash, index }
    };
}

fn consume_comment(line: []const u8, index: usize) struct {Type, usize} {
    return switch(line[index]) {
        '\n' => .{ Type.Comment, index },
        else => consume_comment(line, index + 1)
    };
}

fn consume_string(line: []const u8, index: usize) !struct {Type, usize} {
    var i: usize = 0;
    while (line[index + i] != '"') : (i += 1) {
        if (line[index + i] == '\n') return TokenError.UnterminatedString;
    }

    return .{ Type.String, index + i + 1 };
}

fn consume_equal(line: []const u8, index: usize) struct {Type, usize} {
    return switch(line[index]) {
        '=' => .{ Type.Equal, index + 1 },
        else => .{ Type.Assign, index }
    };
}

fn consume_less(line: []const u8, index: usize) struct {Type, usize} {
    return switch(line[index]) {
        '=' => .{ Type.LessEqual, index + 1 },
        else => .{ Type.Less, index }
    };
}

fn consume_greater(line: []const u8, index: usize) struct {Type, usize} {
    return switch(line[index]) {
        '=' => .{ Type.GreaterEqual, index + 1 },
        else => .{ Type.Greater, index }
    };
}

fn consume_bang(line: []const u8, index: usize) struct {Type, usize} {
    return switch(line[index]) {
        '=' => .{ Type.NotEqual, index + 1 },
        else => .{ Type.Bang, index }
    };
}

fn consume_plus(line: []const u8, index: usize) struct {Type, usize} {
    return switch(line[index]) {
        '=' => .{ Type.PlusEqual, index + 1 },
        else => .{ Type.Plus, index }
    };
}

fn consume_minus(line: []const u8, index: usize) struct {Type, usize} {
    return switch(line[index]) {
        '=' => .{ Type.MinusEqual, index + 1 },
        else => .{ Type.Minus, index }
    };
}

fn consume_star(line: []const u8, index: usize) struct {Type, usize} {
    return switch(line[index]) {
        '=' => .{ Type.StarEqual, index + 1 },
        else => .{ Type.Star, index }
    };
}

fn consume_mod(line: []const u8, index: usize) struct {Type, usize} {
    return switch(line[index]) {
        '=' => .{ Type.ModEqual, index + 1 },
        else => .{ Type.Mod, index }
    };
}

///Perform preliminary scan of the Token stream for
///mistakes in fundamental syntax, raising 
///SyntaxError if one is found
fn parse_syntax(diag: anytype, stream: []Token) SyntaxError!void {
    var last_token: Token = undefined;
    var prev_braces: std.ArrayList(Token) = .empty;
    for (stream) |token| {
        if (token.tok_type == .Newline
            and last_token.tok_type != .Semi
            and last_token.tok_type != .LeftBrace
            and last_token.tok_type != .RightBrace
            and last_token.tok_type != .Comment
            and last_token.tok_type != .Newline) {
            
            diag.* = .{
                .line = token.line,
                .char = token.char,
                .msg = "Missing semicolon at end of statement"
            };

            return SyntaxError.MissingSemicolon;
        }

        const allocator = std.heap.page_allocator;

        switch(token.tok_type) {
            .LeftBrace, .LeftBracket, .LeftParen => {
                prev_braces.append(allocator, token) catch unreachable;
            },
            .RightBrace => {
                const last = prev_braces.getLast();
                if (last.tok_type != .LeftBrace) {
                    diag.* = .{
                        .line = last.line,
                        .char = last.char,
                        .msg = "Opening delimiter has no closing equivalent"
                    };
                    return SyntaxError.MismatchedEnclosingDelimiter;
                } else {
                    _ = prev_braces.pop();
                }
            },
            .RightBracket => {
                const last = prev_braces.getLast();
                if (last.tok_type != .LeftBracket) {
                    diag.* = .{
                        .line = last.line,
                        .char = last.char,
                        .msg = "Opening delimiter has no closing equivalent"
                    };
                    return SyntaxError.MismatchedEnclosingDelimiter;
                } else {
                    _ = prev_braces.pop();
                }
            },
            .RightParen => {
                const last = prev_braces.getLast();
                if (last.tok_type != .LeftParen) {
                    diag.* = .{
                        .line = last.line,
                        .char = last.char,
                        .msg = "Opening delimiter has no closing equivalent"
                    };
                    return SyntaxError.MismatchedEnclosingDelimiter;
                } else {
                    _ = prev_braces.pop();
                }
            },
            else => {}
        }

        if (token.tok_type == .Whitespace) continue;
        last_token = token;
    }
    if (prev_braces.pop()) |last| {
        diag.* = .{
            .line = last.line,
            .char = last.char,
            .msg = "Opening delimiter has no closing equivalent"
        };
        return SyntaxError.MismatchedEnclosingDelimiter;
    }
}
