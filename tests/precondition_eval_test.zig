const std = @import("std");
const parser = @import("parser") ;
const Expression = parser.Expression;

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

    var p = parser.Parser.init(allocator, input);
    defer p.deinit();

    var expr = p.parse() catch |err| {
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


