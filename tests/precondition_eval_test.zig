const std = @import("std");

pub fn main(_: std.process.Init) void {
    const input: []const u8 =
        \\  all(
        \\    eq(InternetGatewayDevice.DeviceInfo.SoftwareVersion,"12345678"),
        \\    any(
        \\      contains(InternetGatewayDevice.DeviceInfo.ProductClass,"GLM"),
        \\      not(eq(InternetGatewayDevice.DeviceInfo.SerialNumber,"12345678")),
        \\      startsWith(InternetGatewayDevice.DeviceInfo.SerialNumber,"12"),
        \\      endsWith(InternetGatewayDevice.DeviceInfo.SerialNumber,"78"),
        \\      eq(InternetGatewayDevice.Device.[0].ID,"DEV-001")
        \\    )
        \\  )
    ;

    const allocator = std.heap.page_allocator;

    var parser = Parser.init(allocator, input);
    defer parser.deinit();

    var expr = parser.parse() catch |err| {
        std.debug.print("Parse error: {any}\n", .{err});
        return;
    };
    defer expr.deinit(allocator);

    std.debug.print("Parsed successfully!\n", .{});
    printExpression(expr, 0);
}

fn printExpression(expr: Expression, indent: u64) void {
    const prefix = "";
    var i: u64 = 0;
    while (i < indent) : (i += 1) {
        std.debug.print("  ", .{});
    }
    switch (expr) {
        .Any => |list| {
            std.debug.print("{s}Any(\n", .{prefix});
            for (list.items) |item| {
                printExpression(item, indent + 1);
            }
            std.debug.print("{s})\n", .{prefix});
        },
        .All => |list| {
            std.debug.print("{s}All(\n", .{prefix});
            for (list.items) |item| {
                printExpression(item, indent + 1);
            }
            std.debug.print("{s})\n", .{prefix});
        },
        .Not => |list| {
            std.debug.print("{s}Not(\n", .{prefix});
            for (list.items) |item| {
                printExpression(item, indent + 1);
            }
            std.debug.print("{s})\n", .{prefix});
        },
        .Equal => |op| {
            std.debug.print("{s}Equal(\"{s}\", \"{s}\")\n", .{ prefix, op.left, op.right });
        },
        .Contains => |op| {
            std.debug.print("{s}Contains(\"{s}\", \"{s}\")\n", .{ prefix, op.left, op.right });
        },
        .Result => |val| {
            std.debug.print("{s}Result({})\n", .{ prefix, val });
        },
        .Match => |val| {
            std.debug.print("{s}Match(\"{s}\")\n", .{ prefix, val });
        },
        .StartsWith => |op| {
            std.debug.print("{s}StartsWith(\"{s}\", \"{s}\")\n", .{ prefix, op.left, op.right });
        },
        .EndsWith => |op| {
            std.debug.print("{s}EndsWith(\"{s}\", \"{s}\")\n", .{ prefix, op.left, op.right });
        },
    }
}


pub const TokenType = enum {
    Identifier,
    String,
    Comma,
    LParen,
    RParen,
    Dot,
    LBracket,
    RBracket,
    Number,
    EOF,
};

pub const Token = struct {
    type: TokenType,
    text: []const u8,
};


pub const Operand = struct {
    left: []const u8,
    right: []const u8,

    pub fn deinit(self: Operand, allocator: std.mem.Allocator) void {
        allocator.free(self.left);
        allocator.free(self.right);
    }
};

pub const Expression = union(enum) {
    Any: std.ArrayList(Expression),
    All: std.ArrayList(Expression),
    Not: std.ArrayList(Expression),
    Equal: Operand,
    Contains: Operand,
    StartsWith: Operand,
    EndsWith: Operand,
    Match: []const u8,
    Result: bool,
    pub fn deinit(self: *Expression, allocator: std.mem.Allocator) void {
        switch (self.*) {
            .Any => |*list| {
                for (list.items) |*item| item.deinit(allocator);
                list.deinit(allocator);
            },
            .All => |*list| {
                for (list.items) |*item| item.deinit(allocator);
                list.deinit(allocator);
            },
            .Not => |*list| {
                for (list.items) |*item| item.deinit(allocator);
                list.deinit(allocator);
            },
            .Equal => |op| op.deinit(allocator),
            .Contains => |op| op.deinit(allocator),
            .StartsWith => |op| op.deinit(allocator),
            .EndsWith => |op| op.deinit(allocator),
            .Match => |text| allocator.free(text),
            .Result => {},
        }
    }
};


const Parser = struct {
    allocator: std.mem.Allocator,
    input: []const u8,
    pos: usize,
    tokens: std.ArrayList(Token),
    token_pos: usize,

    pub fn init(allocator: std.mem.Allocator, input: []const u8) Parser {
        return .{
            .allocator = allocator,
            .input = input,
            .pos = 0,
            .tokens = .empty,
            .token_pos = 0,
        };
    }


    pub fn deinit(self: *Parser) void {
        for (self.tokens.items) |token| {
            if (token.type == .String) {
                self.allocator.free(token.text);
            }
        }
        self.tokens.deinit(self.allocator);
    }

    fn skipWhitespace(self: *Parser) void {
        while (self.pos < self.input.len and std.ascii.isWhitespace(self.input[self.pos])) {
            self.pos += 1;
        }
    }

    fn peekChar(self: *Parser) ?u8 {
        self.skipWhitespace();
        if (self.pos >= self.input.len) return null;
        return self.input[self.pos];
    }

    fn consumeChar(self: *Parser) ?u8 {
        self.skipWhitespace();
        if (self.pos >= self.input.len) return null; const ch = self.input[self.pos]; self.pos += 1;
        return ch;
    }

    fn tokenize(self: *Parser) !void {
        while (self.peekChar() != null) {
            const start_pos = self.pos;
            const ch = self.peekChar().?;

            switch (ch) {
                '(' => {
                    _ = self.consumeChar();
                    try self.tokens.append(self.allocator,.{ .type = .LParen, .text = self.input[start_pos..self.pos] });
                },
                ')' => {
                    _ = self.consumeChar();
                    try self.tokens.append(self.allocator,.{ .type = .RParen, .text = self.input[start_pos..self.pos] });
                },
                ',' => {
                    _ = self.consumeChar();
                    try self.tokens.append(self.allocator,.{ .type = .Comma, .text = self.input[start_pos..self.pos] });
                },
                '.' => {
                    _ = self.consumeChar();
                    try self.tokens.append(self.allocator,.{ .type = .Dot, .text = self.input[start_pos..self.pos] });
                },
                '[' => {
                    _ = self.consumeChar();
                    try self.tokens.append(self.allocator,.{ .type = .LBracket, .text = self.input[start_pos..self.pos] });
                },
                ']' => {
                    _ = self.consumeChar();
                    try self.tokens.append(self.allocator,.{ .type = .RBracket, .text = self.input[start_pos..self.pos] });
                },
                '"' => {
                    // String literal
                    _ = self.consumeChar(); // opening quote
                    const str_start = self.pos;
                    while (self.peekChar() != null and self.peekChar().? != '"') {
                        self.pos += 1;
                    }
                    if (self.peekChar() == null) return error.UnterminatedString;
                    const str_text = try self.allocator.dupe(u8, self.input[str_start..self.pos]);
                    errdefer self.allocator.free(str_text);
                    _ = self.consumeChar(); // closing quote
                    try self.tokens.append(self.allocator,.{ .type = .String, .text = str_text });
                },
                'a'...'z', 'A'...'Z', '_' => {
                    // Identifier
                    while (self.peekChar() != null and (std.ascii.isAlphanumeric(self.peekChar().?) or self.peekChar().? == '_')) {
                        self.pos += 1;
                    }
                    try self.tokens.append(self.allocator,.{ .type = .Identifier, .text = self.input[start_pos..self.pos] });
                },
                '0'...'9' => {
                    // Number
                    while (self.peekChar() != null and std.ascii.isDigit(self.peekChar().?)) {
                        self.pos += 1;
                    }
                    try self.tokens.append(self.allocator,.{ .type = .Number, .text = self.input[start_pos..self.pos] });
                },
                else => return error.InvalidCharacter,
            }
        }
        try self.tokens.append(self.allocator,.{ .type = .EOF, .text = "" });
    }


    fn currentToken(self: *Parser) Token {
        if (self.token_pos >= self.tokens.items.len) {
            return .{ .type = .EOF, .text = "" };
        }
        return self.tokens.items[self.token_pos];
    }

    fn advance(self: *Parser) void {
        self.token_pos += 1;
    }

    fn expect(self: *Parser, expected: TokenType) !void {
        if (self.currentToken().type != expected) {
            return error.UnexpectedToken;
        }
        self.advance();
    }

    pub fn parse(self: *Parser) !Expression {
        try self.tokenize();
        self.token_pos = 0;
        return self.parseExpression();
    }

    fn parseExpression(self: *Parser) !Expression {
        const token = self.currentToken();

        switch (token.type) {
            .String => {
                const text = try self.allocator.dupe(u8, token.text);
                self.advance();
                return Expression{ .Match = text };
            },
            .Identifier => {
                const ident = token.text;
                if (std.mem.eql(u8, ident, "any")) {
                    self.advance();
                    try self.expect(.LParen);
                    var list = std.ArrayList(Expression).empty;
                    errdefer {
                        for (list.items) |*item| item.deinit(self.allocator);
                        list.deinit(self.allocator);
                    }

                    // Parse first expression
                    try list.append(self.allocator,try self.parseExpression());

                    // Parse additional comma-separated expressions
                    while (self.currentToken().type == .Comma) {
                        self.advance();
                        try list.append(self.allocator,try self.parseExpression());
                    }

                    try self.expect(.RParen);
                    return Expression{ .Any = list };
                } else if (std.mem.eql(u8, ident, "all")) {
                    self.advance();
                    try self.expect(.LParen);
                    var list = std.ArrayList(Expression).empty;
                    errdefer {
                        for (list.items) |*item| item.deinit(self.allocator);
                        list.deinit(self.allocator);
                    }

                    try list.append(self.allocator,try self.parseExpression());

                    while (self.currentToken().type == .Comma) {
                        self.advance();
                        try list.append(self.allocator,try self.parseExpression());
                    }

                    try self.expect(.RParen);
                    return Expression{ .All = list };
                } else if (std.mem.eql(u8, ident, "not")) {
                    self.advance();
                    try self.expect(.LParen);
                    var list = std.ArrayList(Expression).empty;
                    errdefer {
                        for (list.items) |*item| item.deinit(self.allocator);
                        list.deinit(self.allocator);
                    }

                    try list.append(self.allocator,try self.parseExpression());
                    try self.expect(.RParen);
                    return Expression{ .Not = list };
                } else if (std.mem.eql(u8, ident, "eq")) {
                    self.advance();
                    try self.expect(.LParen);
                    const left = try self.parseValue();
                    try self.expect(.Comma);
                    const right = try self.parseValue();
                    try self.expect(.RParen);
                    return Expression{ .Equal = .{ .left = left, .right = right } };
                } else if (std.mem.eql(u8, ident, "contains")) {
                    self.advance();
                    try self.expect(.LParen);
                    const left = try self.parseValue();
                    try self.expect(.Comma);
                    const right = try self.parseValue();
                    try self.expect(.RParen);
                    return Expression{ .Contains = .{ .left = left, .right = right } };
                } else if (std.mem.eql(u8, ident, "startsWith")) {
                    self.advance();
                    try self.expect(.LParen);
                    const left = try self.parseValue();
                    try self.expect(.Comma);
                    const right = try self.parseValue();
                    try self.expect(.RParen);
                    return Expression{ .StartsWith = .{ .left = left, .right = right } };
                } else if (std.mem.eql(u8, ident, "endsWith")) {
                    self.advance();
                    try self.expect(.LParen);
                    const left = try self.parseValue();
                    try self.expect(.Comma);
                    const right = try self.parseValue();
                    try self.expect(.RParen);
                    return Expression{ .EndsWith = .{ .left = left, .right = right } };
                } else {
                    return error.UnknownFunction;
                }
            },
            else => return error.ExpectedIdentifier,
        }
    }

    fn parseValue(self: *Parser) ![]const u8 {
        const token = self.currentToken();
        switch (token.type) {
            .String => {
                const text = try self.allocator.dupe(u8, token.text);
                self.advance();
                return text;
            },
            .Identifier => {
                // Could be a dotted path like Internet.Device
                var parts = std.ArrayList([]const u8).empty;
                defer {
                    for (parts.items) |part| self.allocator.free(part);
                    parts.deinit(self.allocator);
                }

                // First identifier
                try parts.append(self.allocator,try self.allocator.dupe(u8, token.text));
                self.advance();

                // Collect .Identifier or .[Number] parts
                while (self.currentToken().type == .Dot) {
                    self.advance(); // skip dot
                    if (self.currentToken().type == .Identifier) {
                        try parts.append(self.allocator, try self.allocator.dupe(u8, self.currentToken().text));
                        self.advance();
                    } else if (self.currentToken().type == .LBracket) {
                        self.advance(); // skip [
                        const index_token = self.currentToken();
                        if (index_token.type != .Number and index_token.type != .Identifier) {
                            return error.ExpectedIndex;
                        }
                        const bracket_part = try std.fmt.allocPrint(self.allocator, "[{s}]", .{index_token.text});
                        try parts.append(self.allocator, bracket_part);
                        self.advance();
                        if (self.currentToken().type != .RBracket) {
                            return error.ExpectedClosingBracket;
                        }
                        self.advance(); // skip ]
                    } else {
                        return error.ExpectedIdentifierOrBracket;
                    }
                }

                // Join with dots
                const total_len = blk: {
                    var len: usize = 0;
                    for (parts.items, 0..) |part, i| {
                        len += part.len;
                        if (i < parts.items.len - 1) len += 1;
                    }
                    break :blk len;
                };

                const result = try self.allocator.alloc(u8, total_len);
                var idx: usize = 0;
                for (parts.items, 0..) |part, i| {
                    @memcpy(result[idx..][0..part.len], part);
                    idx += part.len;
                    if (i < parts.items.len - 1) {
                        result[idx] = '.';
                        idx += 1;
                    }
                }

                return result;
            },
            else => return error.ExpectedValue,
        }
    }
};

// ---------------------------------------------------------------
// Tests
// ---------------------------------------------------------------

fn expectEqualPath(actual: []const u8, expected: []const u8) !void {
    if (!std.mem.eql(u8, actual, expected)) {
        std.debug.print("Expected path '{s}', got '{s}'\n", .{ expected, actual });
        return error.TestExpectedEqual;
    }
}

test "parse simple dotted identifier" {
    const allocator = std.testing.allocator;
    const input = "eq(InternetGatewayDevice.DeviceInfo.SoftwareVersion,\"123\")";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    var expr = try parser.parse();
    defer expr.deinit(allocator);
    try std.testing.expectEqualStrings("InternetGatewayDevice.DeviceInfo.SoftwareVersion", expr.Equal.left);
    try std.testing.expectEqualStrings("123", expr.Equal.right);
}

test "parse bracket-indexed identifier" {
    const allocator = std.testing.allocator;
    const input = "eq(Device.[0].ID,\"DEV-001\")";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    var expr = try parser.parse();
    defer expr.deinit(allocator);
    try std.testing.expectEqualStrings("Device.[0].ID", expr.Equal.left);
    try std.testing.expectEqualStrings("DEV-001", expr.Equal.right);
}

test "parse multiple bracket indices" {
    const allocator = std.testing.allocator;
    const input = "eq(Device.[0].[1].Name,\"Test\")";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    var expr = try parser.parse();
    defer expr.deinit(allocator);
    try std.testing.expectEqualStrings("Device.[0].[1].Name", expr.Equal.left);
}

test "parse bracket with identifier index" {
    const allocator = std.testing.allocator;
    const input = "eq(Device.[primary].ID,\"DEV-002\")";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    var expr = try parser.parse();
    defer expr.deinit(allocator);
    try std.testing.expectEqualStrings("Device.[primary].ID", expr.Equal.left);
}

test "parse nested all/any/not" {
    const allocator = std.testing.allocator;
    const input = "all(eq(A.B,\"1\"),any(contains(C.D,\"2\"),not(eq(E.[0].F,\"3\"))))";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    var expr = try parser.parse();
    defer expr.deinit(allocator);

    try std.testing.expect(expr == .All);
    try std.testing.expectEqual(2, expr.All.items.len);

    const any_expr = expr.All.items[1];
    try std.testing.expect(any_expr == .Any);
    try std.testing.expectEqual(2, any_expr.Any.items.len);

    const not_expr = any_expr.Any.items[1];
    try std.testing.expect(not_expr == .Not);
    try std.testing.expectEqual(1, not_expr.Not.items.len);

    const inner_eq = not_expr.Not.items[0];
    try std.testing.expect(inner_eq == .Equal);
    try std.testing.expectEqualStrings("E.[0].F", inner_eq.Equal.left);
    try std.testing.expectEqualStrings("3", inner_eq.Equal.right);
}

test "parse contains with bracket path" {
    const allocator = std.testing.allocator;
    const input = "contains(InternetGatewayDevice.Device.[0].Class,\"GLM\")";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    var expr = try parser.parse();
    defer expr.deinit(allocator);
    try std.testing.expectEqualStrings("InternetGatewayDevice.Device.[0].Class", expr.Contains.left);
    try std.testing.expectEqualStrings("GLM", expr.Contains.right);
}

test "error on unterminated string" {
    const allocator = std.testing.allocator;
    const input = "eq(A.B,\"unterminated)";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    const result = parser.parse();
    try std.testing.expectError(error.UnterminatedString, result);
}

test "error on missing closing bracket" {
    const allocator = std.testing.allocator;
    const input = "eq(Device.[0.ID,\"x\")";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    const result = parser.parse();
    try std.testing.expectError(error.ExpectedClosingBracket, result);
}

test "error on invalid character" {
    const allocator = std.testing.allocator;
    const input = "eq(A.B,@)";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    const result = parser.parse();
    try std.testing.expectError(error.InvalidCharacter, result);
}

test "error on unknown function" {
    const allocator = std.testing.allocator;
    const input = "unknown(A.B,\"x\")";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    const result = parser.parse();
    try std.testing.expectError(error.UnknownFunction, result);
}

test "error on empty bracket index" {
    const allocator = std.testing.allocator;
    const input = "eq(Device.[].ID,\"x\")";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    const result = parser.parse();
    try std.testing.expectError(error.ExpectedIndex, result);
}

test "parse single identifier without dots" {
    const allocator = std.testing.allocator;
    const input = "eq(Name,\"value\")";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    var expr = try parser.parse();
    defer expr.deinit(allocator);
    try std.testing.expectEqualStrings("Name", expr.Equal.left);
    try std.testing.expectEqualStrings("value", expr.Equal.right);
}

test "parse string match in any" {
    const allocator = std.testing.allocator;
    const input = "any(\"0 BOOTSTRAP\", \"1 SCHEDULE INFORM\")";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    var expr = try parser.parse();
    defer expr.deinit(allocator);

    try std.testing.expect(expr == .Any);
    try std.testing.expectEqual(2, expr.Any.items.len);
    try std.testing.expect(expr.Any.items[0] == .Match);
    try std.testing.expectEqualStrings("0 BOOTSTRAP", expr.Any.items[0].Match);
    try std.testing.expect(expr.Any.items[1] == .Match);
    try std.testing.expectEqualStrings("1 SCHEDULE INFORM", expr.Any.items[1].Match);
}

test "parse string match in not" {
    const allocator = std.testing.allocator;
    const input = "not(\"1 SCHEDULE INFORM\")";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    var expr = try parser.parse();
    defer expr.deinit(allocator);

    try std.testing.expect(expr == .Not);
    try std.testing.expectEqual(1, expr.Not.items.len);
    try std.testing.expect(expr.Not.items[0] == .Match);
    try std.testing.expectEqualStrings("1 SCHEDULE INFORM", expr.Not.items[0].Match);
}

test "parse mixed any/all with matches and eq" {
    const allocator = std.testing.allocator;
    const input = "any(\"0 BOOTSTRAP\", all(not(\"1 SCHEDULE INFORM\"), eq(Device.[0].Status,\"Active\")))";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    var expr = try parser.parse();
    defer expr.deinit(allocator);

    try std.testing.expect(expr == .Any);
    try std.testing.expectEqual(2, expr.Any.items.len);

    try std.testing.expect(expr.Any.items[0] == .Match);
    try std.testing.expectEqualStrings("0 BOOTSTRAP", expr.Any.items[0].Match);

    const all_expr = expr.Any.items[1];
    try std.testing.expect(all_expr == .All);
    try std.testing.expectEqual(2, all_expr.All.items.len);

    const not_expr = all_expr.All.items[0];
    try std.testing.expect(not_expr == .Not);
    try std.testing.expectEqual(1, not_expr.Not.items.len);
    try std.testing.expect(not_expr.Not.items[0] == .Match);
    try std.testing.expectEqualStrings("1 SCHEDULE INFORM", not_expr.Not.items[0].Match);

    const eq_expr = all_expr.All.items[1];
    try std.testing.expect(eq_expr == .Equal);
    try std.testing.expectEqualStrings("Device.[0].Status", eq_expr.Equal.left);
    try std.testing.expectEqualStrings("Active", eq_expr.Equal.right);
}

test "parse startsWith with dotted path" {
    const allocator = std.testing.allocator;
    const input = "startsWith(InternetGatewayDevice.DeviceInfo.ProductClass,\"GLM\")";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    var expr = try parser.parse();
    defer expr.deinit(allocator);
    try std.testing.expect(expr == .StartsWith);
    try std.testing.expectEqualStrings("InternetGatewayDevice.DeviceInfo.ProductClass", expr.StartsWith.left);
    try std.testing.expectEqualStrings("GLM", expr.StartsWith.right);
}

test "parse endsWith with bracket path" {
    const allocator = std.testing.allocator;
    const input = "endsWith(Device.[0].SerialNumber,\"001\")";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    var expr = try parser.parse();
    defer expr.deinit(allocator);
    try std.testing.expect(expr == .EndsWith);
    try std.testing.expectEqualStrings("Device.[0].SerialNumber", expr.EndsWith.left);
    try std.testing.expectEqualStrings("001", expr.EndsWith.right);
}

test "parse nested all with startsWith and endsWith" {
    const allocator = std.testing.allocator;
    const input = "all(startsWith(A.B,\"prefix\"),endsWith(C.[0].D,\"suffix\"))";
    var parser = Parser.init(allocator, input);
    defer parser.deinit();
    var expr = try parser.parse();
    defer expr.deinit(allocator);

    try std.testing.expect(expr == .All);
    try std.testing.expectEqual(2, expr.All.items.len);

    const sw_expr = expr.All.items[0];
    try std.testing.expect(sw_expr == .StartsWith);
    try std.testing.expectEqualStrings("A.B", sw_expr.StartsWith.left);
    try std.testing.expectEqualStrings("prefix", sw_expr.StartsWith.right);

    const ew_expr = expr.All.items[1];
    try std.testing.expect(ew_expr == .EndsWith);
    try std.testing.expectEqualStrings("C.[0].D", ew_expr.EndsWith.left);
    try std.testing.expectEqualStrings("suffix", ew_expr.EndsWith.right);
}


