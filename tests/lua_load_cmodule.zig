const std = @import("std");
const Lua = @import("lua");

pub fn main(_: std.process.Init) !void {
    const allocator = std.heap.page_allocator;
    const vm = try Lua.initLua(allocator);
    defer vm.deinit();

    _ = vm.doString(
        \\ local cjson = require("cjson")
        \\ local tlocal = require("test")
        \\ local ttmp = require("tmp")
        \\ print(cjson.encode({ key = "value"}))
        \\ tlocal.hello()
        \\ ttmp.hello()
    ) catch |err| {
        // Push the last Lua error string onto the stack and read it
        const msg = vm.toString(-1) catch "unknown error";
        std.debug.print("Lua error: {s}\n", .{msg});
        return err;
    };
}
