const std = @import("std");
const builtin = @import("builtin");
const Io = std.Io;

const Diag = struct {
    line: usize,
    char: usize,
    msg: ?[]const u8,
};

const Console = @import("console").Console;

const lexer = @import("Lexer/lexer.zig");
const Token = lexer.Token;
const TokenError = lexer.TokenError;
const SyntaxError = lexer.SyntaxError;

const String = []const u8;
const StringArray = []const String;
const HashMap= std.StringHashMap(String);

const Commands = enum {
    help,
    build,
    run,
    init,
};

const Flags = enum {
    @"--help",
    @"-h",
    
    @"--dest",
    @"-d",

    @"--mode",
    @"-m",

    @"--target",
    @"-t",

    @"--arch",
    @"-a",

    @"--abi",
    @"-A",

    @"--tokenize",
    @"-T",
};

const CLIError = error {
    InvalidExtension,
    ParameterMissing,
    InvalidParameter,
    InvalidFlag,
    SourceNotFound,
    UnsupportedTarget,
};

pub fn main(init: std.process.Init) !void {
    const arena: std.mem.Allocator = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    const io = init.io;

    var diag: Diag = undefined;

    var console: Console = try .new(io, arena);
    parse_args(&diag, args[1..], io, arena) catch |err| {
        switch(err) {
            CLIError.InvalidExtension => {
                console.println("[CLI_ERROR]: Incorrect file format\n", .{});
                console.println("(Remember to use the .cas extension)", .{});
            },
            CLIError.SourceNotFound => {
                console.println("[CLI_ERROR]: Source file not found\n", .{});
                console.println("(Try using 'casper init' in your project directory)", .{});
            },
            CLIError.ParameterMissing => {
                console.println("[CLI_ERROR]: Missing flag parameter\n", .{});
                console.println("(Make sure to specify arguments, i.e. '--dest output/path')", .{});
            },
            TokenError.UnterminatedString => {
                console.println("[TOKEN_ERROR]: Unterminated String", .{});
                console.println("line: {d}, char: {d}", .{diag.line, diag.char});
                if (diag.msg) |msg| {
                    console.println("{s}", .{msg});
                }
            },
            TokenError.FailedToRead => {
                console.println("[TOKEN_ERROR]: Failed to read source file\n", .{});
                console.println("(Make sure the file has read permissions and is not empty)", .{});
            },
            TokenError.InvalidToken => {
                console.println("[TOKEN_ERROR]: {s}\n", .{if (diag.msg) |msg| msg else "Invalid token found in source file" });
                console.println("line: {d}, char: {d}", .{diag.line, diag.char});
                console.println("(Make sure the source file is valid Casper code)", .{});
            },
            SyntaxError.MismatchedEnclosingDelimiter => {
                console.println("[SYNTAX_ERROR]: {s}", .{if (diag.msg) |msg| msg else "Opening block missing closing equivalent" });
                console.println("line: {d}, char: {d}", .{diag.line, diag.char});
            },
            else => {
                console.println("An unknown error occurred :(\n{any}", .{err});
                console.println("line: {d}, char: {d}", .{diag.line, diag.char});
                if (diag.msg) |msg| {
                    console.println("{s}", .{msg});
                }
            }
        }
    };
}

pub fn parse_args(diag: anytype, args: StringArray, io: Io, allocator: std.mem.Allocator) !void {
    if (args.len < 1) {
        try show_help(io, allocator);
        return;
    }

    var console: Console = try .new(io, allocator);

    const command = std.meta.stringToEnum(Commands, args[0]) orelse {
        console.println("Undetected Command: {s}", .{args[0]});
        return;
    };
    const flags = args[1..];
    const cwd = std.Io.Dir.cwd();

    switch(command) {
        .help => {
            @branchHint(.unlikely);

            try show_help(io, allocator);
        },
        .build => {
            @branchHint(.likely);

            var config: HashMap = .init(allocator);
            var first = if (flags.len > 0) flags[0] else "--help";
            var source: String = "";
            if (flags.len > 1 and !std.mem.startsWith(u8, first, "-")) {
                source = first;
                if (!std.mem.endsWith(u8, source, ".cas")) return CLIError.InvalidExtension;
                var file = cwd.openFile(io, source, .{}) catch {
                    diag.* = .{
                        .line = 0,
                        .char = 0,
                        .msg = "Source file not found or lacking read permissions"
                    };
                    return CLIError.SourceNotFound;
                };
                defer file.close(io);

                first = flags[1];
            }
            const first_flag = std.meta.stringToEnum(Flags, first);

            if (first_flag) |flag| {
                switch(flag) {
                    .@"--help", .@"-h" => {
                        try show_build_help(io, allocator);
                        return;
                    },
                    .@"--tokenize", .@"-T" => {
                        if (source.len == 0) return CLIError.ParameterMissing;
                        const tokens = try lexer.tokenize(diag, source, io, allocator);
                        var line: usize = 1;
                        var col: usize = 1;
                        for(tokens.items) |token| {
                            switch(token) {
                                .Whitespace => { col += 1; continue; },
                                .Comment => continue,
                                .Newline => { line += 1; col = 1; continue; },
                                else => {}
                            }
                            const val = switch(token) {
                                inline else => |v| if (@TypeOf(v) == []const u8) v else "" 
                            };
                            console.println("({d}, {d}) [{any}]: {s}", .{line, col, std.meta.activeTag(token), val});
                            
                            col += if(val.len > 1) val.len else 1;
                        }
                        return;
                    },
                    else => {
                        try config.put("source", source);
                    },
                }
            } else {
                try config.put("source", source);
            }
            _ = try build_exe(&config, flags, allocator);
        },
        .run => {
            var config: HashMap = .init(allocator);
            var first = if (flags.len > 0) flags[0] else "--help";
            var source: ?String = null;
            if (flags.len > 1 and !std.mem.startsWith(u8, first, "-")) {
                source = first;
                if (!std.mem.endsWith(u8, source.?, ".cas")) return CLIError.InvalidExtension;
                _ = cwd.openFile(io, source.?, .{}) catch return CLIError.SourceNotFound;

                first = flags[1];
                try config.put("source", source.?);
            }
            switch(std.meta.stringToEnum(Flags, first).?) {
                .@"--help", .@"-h" => {
                    try show_run_help(io, allocator);
                    return;
                },
                else => {
                    console.println("Invalid flag. For usage info use '-h' or '--help'", .{});
                    return;
                }
            }
            const name = try build_exe(&config, flags, allocator); 
            var proc = try std.process.spawn(io, .{
                .argv = &.{name},
            });
            _ = try proc.wait(io);
        },
        .init => {
            _ = try cwd.createFile(io, "main.cas", .{});
        },
    }
}

pub fn show_help(io: Io, allocator: std.mem.Allocator) !void {
    var console: Console = try .new(io, allocator);

    console.println("Casper Usage: casper <command> <args> [optional: flags]\n", .{});
    console.println("Commands:", .{});
    console.println("\thelp - prints this screen", .{});
    console.println("\tbuild <source> [flags] - compiles the source file into an executable", .{});
    console.println("\trun <source> [flags] - compiles the source file into an executable, then runs it", .{});
    console.println("\nNote: run a command with -h/--help to show more specific usage info", .{});
}

pub fn show_build_help(io: Io, allocator: std.mem.Allocator) !void {
    var console: Console = try .new(io, allocator);

    console.println("Usage: casper build <source> [flags]\n", .{});
    console.println("flags:", .{});
    console.println("\t--help(-h): print this help screen", .{});
//    console.println("\t--dest(-d) <path>: specify a destination directory path for the executable", .{});
    console.println("\t--tokenize(-T): view the produced tokens in the output without going through the full compilation", .{});
}

pub fn show_run_help(io: Io, allocator: std.mem.Allocator) !void {
    var console: Console = try .new(io, allocator);

    console.println("Usage: casper run <source> [flags]\n", .{});
    console.println("flags:", .{});
    console.println("\t--help(-h): print this help screen", .{});
}

pub fn build_exe(config: *HashMap, flags: StringArray, allocator: std.mem.Allocator) !String { 
    const source = config.get("source") orelse return CLIError.ParameterMissing;
    for (flags, 0..) |flag, i| {
        switch(std.meta.stringToEnum(Flags, flag) orelse continue) {
            .@"--dest", .@"-d" => {
                if (i + 1 < flags.len) {
                    const dest = flags[i + 1];
                    try config.put("destination", dest);
                } else {
                    return CLIError.ParameterMissing;
                }
            },
            .@"--mode", .@"-m" => {
                if (i + 1 < flags.len) {
                    const mode = flags[i + 1];
                    if (std.mem.eql(u8, mode, "debug") and std.mem.eql(u8, mode, "release")) {
                        return CLIError.InvalidParameter;
                    }
                    try config.put("mode", mode);
                } else {
                    return CLIError.ParameterMissing;
                }
            },
            .@"--target", .@"-t" => {
                if (i + 1 < flags.len) {
                    const target = flags[i + 1];
                    try config.put("target", target);
                } else {
                    return CLIError.ParameterMissing;
                }
            },
            else => {
                if (std.mem.startsWith(u8, flag, "-")) {
                    return CLIError.InvalidFlag;
                }
                continue;
            }
        }
    }
    const target = builtin.target.os.tag;
    const arch = builtin.cpu.arch;
    const abi = builtin.target.abi;
    
    //switch(abi) {}

    _ = try config.getOrPutValue("mode", "debug");
    _ = try config.getOrPutValue("target", @tagName(target));
    _ = try config.getOrPutValue("arch", @tagName(arch));
    _ = try config.getOrPutValue("abi", @tagName(abi));
    try config.put("extension", builtin.target.exeFileExt());
    const destination = config.get("destination") orelse "./casper-out/main";

    _ = allocator;
    _ = source;

    return destination;
}
