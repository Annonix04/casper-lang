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
//WIP Token tagged union (to replace struct)
//pub const Token = union(enum) {
//    Num: struct { val: []u8, line: usize, char: usize }
//};

///The Token struct to hold meta-data belonging to 
///an individual Token
pub const Token = union(enum) {
    Num: []const u8,
    String: []const u8,
    Format,

    LeftParen,
    RightParen,
    LeftBrace,
    RightBrace,
    LeftBracket,
    RightBracket,
    
    Less,
    Greater,
    LessEqual: []const u8,
    GreaterEqual: []const u8,
    Equal: []const u8,
    NotEqual: []const u8,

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
    Mod,
    PlusEqual: []const u8,
    MinusEqual: []const u8,
    StarEqual: []const u8,
    SlashEqual: []const u8,
    ModEqual: []const u8,
    Ampersand,
    Pipe,
    Caret,

    Bang,
    At,
    Hash,

    Ident: []const u8,
    Reserved: Keyword,

    Comment: []const u8,

    Newline,
    Whitespace,

    pub fn get_length(self: Token) usize {
        return switch(self) {
            .Ident, .Num, .String => |i| i.len,
            .PlusEqual, .MinusEqual, .StarEqual, .SlashEqual, .ModEqual, .Equal, .NotEqual, .LessEqual, .GreaterEqual => 2,
            else => 1
        };
    }
};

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

        var char_number: usize = 0;

        //Token construction
        while (char_number < line.len) {
            var index = char_number + 1;
            const token: Token = switch(line[char_number]) {
                '0'...'9' => consume_num(line,char_number,&index),
                'a'...'z', 'A'...'Z', '_' => consume_ident(line,char_number, &index),
                '"' => consume_string(line,char_number,&index) catch |err| {
                    diag.* = .{
                        .line = line_number,
                        .char = char_number + 1,
                        .msg = if (err == TokenError.UnterminatedString) "Unterminated string literal" else "Unknown error when parsing string token"
                    };
                    return err;
                },
                '=' => consume_equal(line, &index),
                '<' => consume_less(line, &index),
                '>' => consume_greater(line, &index),
                '!' => consume_bang(line, &index),
                '+' => consume_plus(line, &index),
                '-' => consume_minus(line, &index),
                '*' => consume_star(line, &index),
                '/' => consume_slash(line,char_number, &index),
                '%' => consume_mod(line, &index),
                '#' => Token.Hash,
                '$' => Token.Format,
                ' ', '\t' => Token.Whitespace,
                '\n' => Token.Newline,
                '.' => Token.Dot,
                '(' => Token.LeftParen,
                ')' => Token.RightParen,
                '{' => Token.LeftBrace,
                '}' => Token.RightBrace,
                '[' => Token.RightBracket,
                ']' => Token.LeftBracket,
                '@' => Token.At,
                ',' => Token.Comma,
                ';' => Token.Semi,
                ':' => Token.Colon,
                else => Token.Whitespace
            };

            if (std.meta.activeTag(token) == .Num) {
                const n = &token.Num;
                const output = try allocator.alloc(u8, std.mem.replacementSize(u8, n.*, "_", ""));
                _ = std.mem.replace(u8, n.*, "_", "", output);
            }

            try tokens.append(allocator, token);

            char_number = index;
        }
        line_number += 1;
    }
    
    try parse_syntax(diag, tokens.items);
    return tokens;
}

fn consume_num(line: []const u8, char: usize, index: *usize) Token {
    switch(line[index.*]) {
        '0'...'9', '_' => { index.* += 1; return consume_num(line,char,index); },
        '.' => { index.* += 1; return consume_float(line,char,index); },
        else => return Token { .Num = line[char..index.*] }
    }
}

fn consume_float(line: []const u8, char: usize, index: *usize) Token {
    switch(line[index.*]) {
        '0'...'9', '_' =>  { index.* += 1; return consume_float(line,char,index); },
        else => return Token { .Num = line[char..index.*] }
    }
}

fn consume_ident(line: []const u8, char: usize, index: *usize) Token {
    switch(line[index.*]) {
        'a'...'z', 'A'...'Z', '0'...'9', '_' => { index.* += 1; return consume_ident(line,char,index); },
        else => return Token { .Ident = line[char..index.*] }
    } 
}

fn consume_slash(line: []const u8, char: usize, index: *usize) Token {
    switch(line[index.*]) {
        '/' => { index.* += 1; return consume_comment(line, char, index); },
        '=' => return Token { .SlashEqual = "/=" },
        else => return Token.Slash
    }
}

fn consume_comment(line: []const u8, char: usize, index: *usize) Token {
    switch(line[index.*]) {
        '\n' => return Token { .Comment = line[char..index.*] },
        else => { index.* += 1; return consume_comment(line, char, index); }
    }
}

fn consume_string(line: []const u8, char: usize, index: *usize) !Token {
    var i: usize = 0;
    while (line[index.* + i] != '"') : (i += 1) {
        if (line[index.* + i] == '\n') return TokenError.UnterminatedString;
    }

    index.* += i + 1;
    return Token { .String = line[char..index.*] };
}

fn consume_equal(line: []const u8, index: *usize) Token {
    switch(line[index.*]) {
        '=' => { index.* += 1; return Token { .Equal = "==" }; },
        else => return Token.Assign 
    }
}

fn consume_less(line: []const u8, index: *usize) Token { 
    switch(line[index.*]) {
        '=' => { index.* += 1; return Token { .LessEqual = "<=" }; },
        else => return Token.Less
    }
}

fn consume_greater(line: []const u8, index: *usize) Token {
    switch(line[index.*]) {
        '=' => { index.* += 1; return  Token { .GreaterEqual = ">=" }; },
        else => return Token.Greater
    }
}

fn consume_bang(line: []const u8, index: *usize) Token {
    switch(line[index.*]) {
        '=' => { index.* += 1; return Token { .NotEqual = "!=" }; },
        else => return Token.Bang
    }
}

fn consume_plus(line: []const u8, index: *usize) Token {
    switch(line[index.*]) {
        '=' => { index.* += 1; return Token { .PlusEqual = "+=" }; },
        else => return Token.Plus
    }
}

fn consume_minus(line: []const u8, index: *usize) Token {
    switch(line[index.*]) {
        '=' => { index.* += 1; return Token { .MinusEqual = "-=" }; },
        else => return Token.Minus
    }
}

fn consume_star(line: []const u8, index: *usize) Token {
    switch(line[index.*]) {
        '=' => { index.* += 1; return Token { .StarEqual = "*=" }; },
        else => return Token.Star
    }
}

fn consume_mod(line: []const u8, index: *usize) Token {
    switch(line[index.*]) {
        '=' => { index.* += 1; return Token { .ModEqual = "%=" }; },
        else => return Token.Mod
    }
}

///Perform preliminary scan of the Token stream for
///mistakes in fundamental syntax, raising 
///SyntaxError if one is found
fn parse_syntax(diag: anytype, stream: []Token) SyntaxError!void {
    var last_token: Token = undefined;
    var prev_braces: std.ArrayList(Token) = .empty;
    var line: usize = 1;
    var col: usize = 1;
    for (stream) |token| {
        const curr_type = std.meta.activeTag(token);
        const last_type = std.meta.activeTag(last_token);
        if (curr_type == .Newline
            and last_type != .Semi
            and last_type != .LeftBrace
            and last_type != .RightBrace
            and last_type != .Comment
            and last_type != .Newline) {
            
            diag.* = .{
                .line = line,
                .char = col,
                .msg = "Missing semicolon at end of statement"
            };

            return SyntaxError.MissingSemicolon;
        }

        const allocator = std.heap.page_allocator;

        switch(curr_type) {
            .LeftBrace, .LeftBracket, .LeftParen => {
                prev_braces.append(allocator, token) catch unreachable;
                col += 1;
            },
            .RightBrace => {
                const last = prev_braces.getLast();
                if (std.meta.activeTag(last) != .LeftBrace) {
                    diag.* = .{
                        .line = line,
                        .char = col,
                        .msg = "Opening delimiter has no closing equivalent"
                    };
                    return SyntaxError.MismatchedEnclosingDelimiter;
                } else {
                    _ = prev_braces.pop();
                    col += 1;
                }
            },
            .RightBracket => {
                const last = prev_braces.getLast();
                if (std.meta.activeTag(last) != .LeftBracket) {
                    diag.* = .{
                        .line = line,
                        .char = col,
                        .msg = "Opening delimiter has no closing equivalent"
                    };
                    return SyntaxError.MismatchedEnclosingDelimiter;
                } else {
                    _ = prev_braces.pop();
                    col += 1;
                }
            },
            .RightParen => {
                const last = prev_braces.getLast();
                if (std.meta.activeTag(last) != .LeftParen) {
                    diag.* = .{
                        .line = line,
                        .char = col,
                        .msg = "Opening delimiter has no closing equivalent"
                    };
                    return SyntaxError.MismatchedEnclosingDelimiter;
                } else {
                    _ = prev_braces.pop();
                    col += 1;
                }
            },
            else => { col += token.get_length(); }
        }

        if (curr_type == .Whitespace) continue;
        last_token = token;
        line += 1;
    }
    if (prev_braces.pop()) |_| {
        diag.* = .{
            .line = line,
            .char = col,
            .msg = "Opening delimiter has no closing equivalent"
        };
        return SyntaxError.MismatchedEnclosingDelimiter;
    }
}
