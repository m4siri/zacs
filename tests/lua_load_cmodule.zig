const std = @import("std");
const zlua = @import("zlua");

pub fn main(_: std.process.Init) !void {
    const allocator = std.heap.page_allocator;
    var lua = try zlua.Lua.init(allocator);
    defer lua.deinit();
    lua.openBase();
    lua.openLibs();

    var bytes: std.Io.Writer.Allocating = .init(allocator);
    defer bytes.deinit();

    lua.pushClosure(zlua.wrap(myLuaFunction), 1);
    lua.setGlobal("myLuaFunction");
    lua.pushLightUserdata(&bytes.writer);

    try lua.doString(
        \\myLuaFunction("hello")
    );

    const result = try bytes.toOwnedSlice();
    std.debug.print("result: {s}\n", .{result});
    allocator.free(result);
}

fn myLuaFunction(L: *zlua.Lua) c_int {
    const writer = L.toUserdata(std.Io.Writer, zlua.Lua.upvalueIndex(1)) catch return 0;

    writer.print("Hello from Lua closure!\n", .{}) catch {};

    return 0; // no return values
}
