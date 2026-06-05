const std = @import("std");
const zlua = @import("zlua");
const soap = @import("soap");
const cwmp = @import("cwmp");
const log = std.log.scoped(.server);
const xml = @import("xml");

const Lua = zlua.Lua;
const SoapBody = soap.SoapBody;
const cwmpRPC = cwmp.cwmpRPC;
const cwmpModel = cwmp.cwmpModel;

pub fn initLua(allocator: std.mem.Allocator, http_server: *std.http.Server, cwmp_version: *cwmp.Version) !*Lua {
    var lua = try Lua.init(allocator);
    lua.openBase();
    lua.openLibs();

    _ = setup_paths(lua);

    lua.pushLightUserdata(http_server);
    lua.pushLightUserdata(cwmp_version);
    lua.pushClosure(zlua.wrap(getParameterValues), 2);
    lua.setGlobal("getParameterValues");

    return lua;
}

fn setup_paths(lua: *Lua) void {
    _ = lua.getGlobal("package");

    _ = lua.pushString("/Users/siri/zacs/?.lua;/tmp/?.lua;;");
    _ = lua.setField(-2, "path");

    _ = lua.pushString("/nix/store/bnlzv65yjh1j81mjnnfh8xing3a20kqz-luajit2.1-lua-cjson-2.1.0.10-1/lib/lua/5.1/?.so;;");
    _ = lua.setField(-2, "cpath");

    lua.pop(1);
}

fn sendSoapResponse(req: *std.http.Server.Request, allocator: std.mem.Allocator, body: soap.SoapBody, version: ?cwmp.Version) void {
    const env: soap.Envelope = .{
        .body = body,
        .cwmp_version = version,
        .headers = .empty,
        .allocator = allocator,
    };

    var bytes: std.Io.Writer.Allocating = .init(allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(allocator, &bytes.writer, .{});
    defer xml_writer.deinit();

    soap.serializeSoapEnvelope(&xml_writer, env) catch return;
    req.respond(bytes.written(), .{ .status = .ok }) catch return;
}

fn expectedResponseTag(request_tag: std.meta.Tag(soap.SoapBody)) ?std.meta.Tag(soap.SoapBody) {
    return switch (request_tag) {
        .GetParameterValues => .GetParameterValuesResponse,
        .SetParameterValues => .SetParameterValuesResponse,
        .AddObject => .AddObjectResponse,
        .DeleteObject => .DeleteObjectResponse,
        .GetParameterNames => .GetParameterNamesResponse,
        .GetParameterAttributes => .GetParameterAttributesResponse,
        .SetParameterAttributes => .SetParameterAttributesResponse,
        .Download => .DownloadResponse,
        .ScheduleInform => .ScheduleInformResponse,
        .GetRPCMethods => .GetRPCMethodsResponse,
        else => null,
    };
}

fn call(lua: *Lua, allocator: std.mem.Allocator, rpc_body: soap.SoapBody, version: cwmp.Version, http_server: *std.http.Server) !i32 {
    std.debug.print("waiting for header\n", .{});
    var next_req = http_server.receiveHead() catch return 0;
    std.debug.print("received header\n", .{});

    sendSoapResponse(&next_req, allocator, rpc_body, version);

    const cpe_req = http_server.receiveHead() catch return 0;

    var cpe_buffer: [16384]u8 = undefined;
    const cpe_body_reader = http_server.reader.bodyReader(&cpe_buffer, cpe_req.head.transfer_encoding, cpe_req.head.content_length);
    var cpe_envelope = soap.deserializeSoapEnvelope(allocator, cpe_body_reader) catch |err| {
        log.err("failed to deserialize CPE response: {}", .{err});
        return 0;
    };
    std.debug.print("Deserialized: {any}\n", .{cpe_envelope});
    defer cpe_envelope.deinit();

    var n_results: i32 = 0;
    if (cpe_envelope.body) |body| {
        n_results = switch (body) {
            .Fault => pushError(lua, body),
            else => blk: {
                if (expectedResponseTag(std.meta.activeTag(rpc_body))) |expected| {
                    if (std.meta.activeTag(body) != expected) {
                        log.err("expected {s} but got {s}", .{ @tagName(expected), @tagName(std.meta.activeTag(body)) });
                        return pushErrorMessage(lua, "unexpected response type from CPE");
                    }
                }
                break :blk pushResult(lua, body) catch {
                    log.err("failed to push result to lua", .{});
                    return 0;
                };
            },
        };
    }
    std.debug.print("RESULTS {d}\n", .{n_results});
    return n_results;
}

// we don't want to allocate in lua's allocator
// cause then we will have to setup gc functions
fn buildGetParameterValues(lua: *Lua, allocator: std.mem.Allocator) !cwmpRPC.GetParameterValues {
    const parameter = try lua.toString(1);
    errdefer lua.pop(1);

    var parameter_names = std.ArrayList([]const u8).empty;

    errdefer {
        for (parameter_names.items) |item| allocator.free(item);
        parameter_names.deinit(allocator);
    }
    const duped = try allocator.dupe(u8, parameter);
    errdefer allocator.free(duped);

    _ = try parameter_names.append(allocator, duped);

    return cwmpRPC.GetParameterValues{ .parameter_names = parameter_names };
}

fn getParameterValues(lua: *Lua) !c_int {
    const allocator = lua.allocator();
    const http_server = lua.toUserdata(std.http.Server, zlua.Lua.upvalueIndex(1)) catch {
        lua.pushNil();
        lua.newTable();
        _ = lua.pushString("Failed to get upvalue ");
        lua.setField(-2, "error_message");
        return 2;
    };
    const version = lua.toUserdata(cwmp.Version, zlua.Lua.upvalueIndex(2)) catch {
        lua.pushNil();
        lua.newTable();
        _ = lua.pushString("Failed to get upvalue ");
        lua.setField(-2, "error_message");
        return 2;
    };

    var rpc = buildGetParameterValues(lua, allocator) catch {
        lua.pushNil();
        lua.newTable();
        _ = lua.pushString("Failed building GetParameterValues");
        lua.setField(-2, "error_message");
        return 2;
    };
    defer rpc.deinit(allocator);

    const result = call(lua, allocator, SoapBody{ .GetParameterValues = rpc }, version.*, http_server) catch |err| {
        log.err("call failed: {}", .{err});
        return pushErrorMessage(lua, "RPC call failed");
    };
    if (result == 0) {
        return pushErrorMessage(lua, "no response received from CPE");
    }
    std.debug.print("returning {d}, received : {d}", .{ result, result });
    return result;
}

//fn getParameterValuesMulti(lua: *Lua) !i32 {
//    if (!lua.isTable(1)) return error.ExpectedTable;
//
//    const rpc = lua.newUserdata(ExecutionRequest);
//    errdefer lua.pop(1);
//
//    const allocator = lua.allocator();
//    var parameter_names = std.ArrayList([]const u8).empty;
//
//    errdefer {
//        for (parameter_names.items) |item| allocator.free(item);
//        parameter_names.deinit(allocator);
//    }
//
//    const len = lua.lenRaw(1);
//    var i: usize = 1;
//    while (i <= len) : (i += 1) {
//        lua.pushInteger(@intCast(i));
//        _ = lua.getTable(1);
//        const param = try lua.toString(-1);
//        const duped = try allocator.dupe(u8, param);
//        parameter_names.append(allocator, duped) catch |err| {
//            allocator.free(duped);
//            return err;
//        };
//        lua.pop(1);
//    }
//
//    rpc.* = ExecutionRequest{ .soap = SoapBody{ .GetParameterValues = cwmpRPC.GetParameterValues{ .parameter_names = parameter_names } } };
//
//    lua.newTable();
//    lua.pushFunction(zlua.wrap(getParameterValuesGc));
//    lua.setField(-2, "__gc");
//    lua.setMetatable(-2);
//
//    return lua.yield(1);
//}
//
//fn setParameterValuesGc(lua: *Lua) i32 {
//    const allocator = lua.allocator();
//    const rpc = lua.toUserdata(ExecutionRequest, 1) catch return 0;
//    switch (rpc.soap) {
//        .SetParameterValues => |*spv| {
//            spv.parameter_list.deinit(allocator);
//            allocator.free(spv.parameter_key);
//        },
//        else => {},
//    }
//    return 0;
//}
//
//fn setParameterValues(lua: *Lua) !i32 {
//    const name = try lua.toString(1);
//    const value = try lua.toString(2);
//    const parameter_key = try lua.toString(3);
//
//    const rpc = lua.newUserdata(ExecutionRequest);
//    errdefer lua.pop(1);
//
//    const allocator = lua.allocator();
//
//    const duped_name = try allocator.dupe(u8, name);
//    errdefer allocator.free(duped_name);
//
//    const duped_value = try allocator.dupe(u8, value);
//    errdefer allocator.free(duped_value);
//
//    const duped_key = try allocator.dupe(u8, parameter_key);
//    errdefer allocator.free(duped_key);
//
//    var parameters = std.ArrayList(cwmpModel.ParameterValueStruct).empty;
//    errdefer parameters.deinit(allocator);
//
//    try parameters.append(allocator, .{
//        .name = duped_name,
//        .value = .{ .content = duped_value, .type = null },
//    });
//
//    rpc.* = ExecutionRequest{ .soap = SoapBody{ .SetParameterValues = cwmpRPC.SetParameterValues{
//        .parameter_list = .{ .parameters = parameters },
//        .parameter_key = duped_key,
//    } } };
//
//    lua.newTable();
//    lua.pushFunction(zlua.wrap(setParameterValuesGc));
//    lua.setField(-2, "__gc");
//    lua.setMetatable(-2);
//
//    return lua.yield(1);
//}
//
//fn setParameterValuesMulti(lua: *Lua) !i32 {
//    if (!lua.isTable(1)) return error.ExpectedTable;
//    const parameter_key = try lua.toString(2);
//
//    const rpc = lua.newUserdata(ExecutionRequest);
//    errdefer lua.pop(1);
//
//    const allocator = lua.allocator();
//
//    const duped_key = try allocator.dupe(u8, parameter_key);
//    errdefer allocator.free(duped_key);
//
//    var parameters = std.ArrayList(cwmpModel.ParameterValueStruct).empty;
//    errdefer {
//        for (parameters.items) |item| {
//            allocator.free(item.name);
//            allocator.free(item.value.content);
//        }
//        parameters.deinit(allocator);
//    }
//
//    const len = lua.lenRaw(1);
//    var i: usize = 1;
//    while (i <= len) : (i += 1) {
//        lua.pushInteger(@intCast(i));
//        _ = lua.getTable(1);
//
//        if (!lua.isTable(-1)) {
//            lua.pop(1);
//            return error.ExpectedTable;
//        }
//
//        lua.pushInteger(1);
//        _ = lua.getTable(-2);
//        const name = try lua.toString(-1);
//        lua.pop(1);
//
//        lua.pushInteger(2);
//        _ = lua.getTable(-2);
//        const value = try lua.toString(-1);
//        lua.pop(1);
//
//        lua.pop(1);
//
//        const duped_name = try allocator.dupe(u8, name);
//        const duped_value = allocator.dupe(u8, value) catch |err| {
//            allocator.free(duped_name);
//            return err;
//        };
//        parameters.append(allocator, .{
//            .name = duped_name,
//            .value = .{ .content = duped_value, .type = null },
//        }) catch |err| {
//            allocator.free(duped_name);
//            allocator.free(duped_value);
//            return err;
//        };
//    }
//
//    rpc.* = ExecutionRequest{ .soap = SoapBody{ .SetParameterValues = cwmpRPC.SetParameterValues{
//        .parameter_list = .{ .parameters = parameters },
//        .parameter_key = duped_key,
//    } } };
//
//    lua.newTable();
//    lua.pushFunction(zlua.wrap(setParameterValuesGc));
//    lua.setField(-2, "__gc");
//    lua.setMetatable(-2);
//
//    return lua.yield(1);
//}
//
//fn addObjectGc(lua: *Lua) i32 {
//    const allocator = lua.allocator();
//    const rpc = lua.toUserdata(ExecutionRequest, 1) catch return 0;
//    switch (rpc.soap) {
//        .AddObject => |*ao| {
//            allocator.free(ao.object_name);
//            allocator.free(ao.parameter_key);
//        },
//        else => {},
//    }
//    return 0;
//}
//
//fn addObject(lua: *Lua) !i32 {
//    const object_name = try lua.toString(1);
//    const parameter_key = try lua.toString(2);
//
//    const rpc = lua.newUserdata(ExecutionRequest);
//    errdefer lua.pop(1);
//
//    const allocator = lua.allocator();
//
//    const duped_name = try allocator.dupe(u8, object_name);
//    errdefer allocator.free(duped_name);
//
//    const duped_key = try allocator.dupe(u8, parameter_key);
//    errdefer allocator.free(duped_key);
//
//    rpc.* = ExecutionRequest{ .soap = SoapBody{ .AddObject = cwmpRPC.AddObject{
//        .object_name = duped_name,
//        .parameter_key = duped_key,
//    } } };
//
//    lua.newTable();
//    lua.pushFunction(zlua.wrap(addObjectGc));
//    lua.setField(-2, "__gc");
//    lua.setMetatable(-2);
//
//    return lua.yield(1);
//}
//
//fn deleteObjectGc(lua: *Lua) i32 {
//    const allocator = lua.allocator();
//    const rpc = lua.toUserdata(ExecutionRequest, 1) catch return 0;
//    switch (rpc.soap) {
//        .DeleteObject => |*dobj| {
//            allocator.free(dobj.object_name);
//            allocator.free(dobj.parameter_key);
//        },
//        else => {},
//    }
//    return 0;
//}
//
//fn deleteObject(lua: *Lua) !i32 {
//    const object_name = try lua.toString(1);
//    const parameter_key = try lua.toString(2);
//
//    const rpc = lua.newUserdata(ExecutionRequest);
//    errdefer lua.pop(1);
//
//    const allocator = lua.allocator();
//
//    const duped_name = try allocator.dupe(u8, object_name);
//    errdefer allocator.free(duped_name);
//
//    const duped_key = try allocator.dupe(u8, parameter_key);
//    errdefer allocator.free(duped_key);
//
//    rpc.* = ExecutionRequest{ .soap = SoapBody{ .DeleteObject = cwmpRPC.DeleteObject{
//        .object_name = duped_name,
//        .parameter_key = duped_key,
//    } } };
//
//    lua.newTable();
//    lua.pushFunction(zlua.wrap(deleteObjectGc));
//    lua.setField(-2, "__gc");
//    lua.setMetatable(-2);
//
//    return lua.yield(1);
//}
//
//fn scheduleInformGc(lua: *Lua) i32 {
//    const allocator = lua.allocator();
//    const rpc = lua.toUserdata(ExecutionRequest, 1) catch return 0;
//    switch (rpc.soap) {
//        .ScheduleInform => |*si| {
//            allocator.free(si.command_key);
//        },
//        else => {},
//    }
//    return 0;
//}
//
//fn scheduleInform(lua: *Lua) !i32 {
//    const command_key = try lua.toString(1);
//    const delay_seconds = try lua.toInteger(2);
//
//    const rpc = lua.newUserdata(ExecutionRequest);
//    errdefer lua.pop(1);
//
//    const allocator = lua.allocator();
//    const duped_key = try allocator.dupe(u8, command_key);
//    errdefer allocator.free(duped_key);
//
//    rpc.* = ExecutionRequest{ .soap = SoapBody{ .ScheduleInform = cwmpRPC.ScheduleInform{
//        .command_key = duped_key,
//        .delay_seconds = @intCast(delay_seconds),
//    } } };
//
//    lua.newTable();
//    lua.pushFunction(zlua.wrap(scheduleInformGc));
//    lua.setField(-2, "__gc");
//    lua.setMetatable(-2);
//
//    return lua.yield(1);
//}
//
//fn getParameterNamesGc(lua: *Lua) i32 {
//    const allocator = lua.allocator();
//    const rpc = lua.toUserdata(ExecutionRequest, 1) catch return 0;
//    switch (rpc.soap) {
//        .GetParameterNames => |*gpn| {
//            allocator.free(gpn.parameter_path);
//        },
//        else => {},
//    }
//    return 0;
//}
//
//fn getParameterNames(lua: *Lua) !i32 {
//    const parameter_path = try lua.toString(1);
//    const next_level = lua.toBoolean(2);
//
//    const rpc = lua.newUserdata(ExecutionRequest);
//    errdefer lua.pop(1);
//
//    const allocator = lua.allocator();
//    const duped_path = try allocator.dupe(u8, parameter_path);
//    errdefer allocator.free(duped_path);
//
//    rpc.* = ExecutionRequest{ .soap = SoapBody{ .GetParameterNames = cwmpRPC.GetParameterNames{
//        .parameter_path = duped_path,
//        .next_level = next_level,
//    } } };
//
//    lua.newTable();
//    lua.pushFunction(zlua.wrap(getParameterNamesGc));
//    lua.setField(-2, "__gc");
//    lua.setMetatable(-2);
//
//    return lua.yield(1);
//}
//
//fn getParameterAttributesGc(lua: *Lua) i32 {
//    const allocator = lua.allocator();
//    const rpc = lua.toUserdata(ExecutionRequest, 1) catch return 0;
//    switch (rpc.soap) {
//        .GetParameterAttributes => |*gpa| {
//            for (gpa.parameter_names.items) |item| allocator.free(item);
//            gpa.parameter_names.deinit(allocator);
//        },
//        else => {},
//    }
//    return 0;
//}
//
//fn getParameterAttributes(lua: *Lua) !i32 {
//    const parameter = try lua.toString(1);
//
//    const rpc = lua.newUserdata(ExecutionRequest);
//    errdefer lua.pop(1);
//
//    const allocator = lua.allocator();
//    var parameter_names = std.ArrayList([]const u8).empty;
//    errdefer {
//        for (parameter_names.items) |item| allocator.free(item);
//        parameter_names.deinit(allocator);
//    }
//    const duped = try allocator.dupe(u8, parameter);
//    errdefer allocator.free(duped);
//    _ = try parameter_names.append(allocator, duped);
//
//    rpc.* = ExecutionRequest{ .soap = SoapBody{ .GetParameterAttributes = cwmpRPC.GetParameterAttributes{ .parameter_names = parameter_names } } };
//
//    lua.newTable();
//    lua.pushFunction(zlua.wrap(getParameterAttributesGc));
//    lua.setField(-2, "__gc");
//    lua.setMetatable(-2);
//
//    return lua.yield(1);
//}
//
//fn getParameterAttributesMulti(lua: *Lua) !i32 {
//    if (!lua.isTable(1)) return error.ExpectedTable;
//
//    const rpc = lua.newUserdata(ExecutionRequest);
//    errdefer lua.pop(1);
//
//    const allocator = lua.allocator();
//    var parameter_names = std.ArrayList([]const u8).empty;
//    errdefer {
//        for (parameter_names.items) |item| allocator.free(item);
//        parameter_names.deinit(allocator);
//    }
//
//    const len = lua.lenRaw(1);
//    var i: usize = 1;
//    while (i <= len) : (i += 1) {
//        lua.pushInteger(@intCast(i));
//        _ = lua.getTable(1);
//        const param = try lua.toString(-1);
//        const duped = try allocator.dupe(u8, param);
//        parameter_names.append(allocator, duped) catch |err| {
//            allocator.free(duped);
//            return err;
//        };
//        lua.pop(1);
//    }
//
//    rpc.* = ExecutionRequest{ .soap = SoapBody{ .GetParameterAttributes = cwmpRPC.GetParameterAttributes{ .parameter_names = parameter_names } } };
//
//    lua.newTable();
//    lua.pushFunction(zlua.wrap(getParameterAttributesGc));
//    lua.setField(-2, "__gc");
//    lua.setMetatable(-2);
//
//    return lua.yield(1);
//}
//
//fn setParameterAttributesGc(lua: *Lua) i32 {
//    const allocator = lua.allocator();
//    const rpc = lua.toUserdata(ExecutionRequest, 1) catch return 0;
//    switch (rpc.soap) {
//        .SetParameterAttributes => |*spa| {
//            for (spa.parameter_list.items) |*item| item.deinit(allocator);
//            spa.parameter_list.deinit(allocator);
//            allocator.free(spa.parameter_key);
//        },
//        else => {},
//    }
//    return 0;
//}
//
//fn setParameterAttributes(lua: *Lua) !i32 {
//    const name = try lua.toString(1);
//    const notification_change = lua.toBoolean(2);
//    const notification = try lua.toInteger(3);
//    const access_list_change = lua.toBoolean(4);
//    if (!lua.isTable(5)) return error.ExpectedTable;
//    const parameter_key = try lua.toString(6);
//
//    const rpc = lua.newUserdata(ExecutionRequest);
//    errdefer lua.pop(1);
//
//    const allocator = lua.allocator();
//
//    const duped_name = try allocator.dupe(u8, name);
//    errdefer allocator.free(duped_name);
//
//    const duped_key = try allocator.dupe(u8, parameter_key);
//    errdefer allocator.free(duped_key);
//
//    var access_list = std.ArrayList([]const u8).empty;
//    errdefer {
//        for (access_list.items) |item| allocator.free(item);
//        access_list.deinit(allocator);
//    }
//
//    const access_len = lua.lenRaw(5);
//    var i: usize = 1;
//    while (i <= access_len) : (i += 1) {
//        lua.pushInteger(@intCast(i));
//        _ = lua.getTable(5);
//        const item_str = try lua.toString(-1);
//        const duped_item = try allocator.dupe(u8, item_str);
//        access_list.append(allocator, duped_item) catch |err| {
//            allocator.free(duped_item);
//            return err;
//        };
//        lua.pop(1);
//    }
//
//    var parameter_list = std.ArrayList(cwmpModel.SetParameterAttributesStruct).empty;
//    errdefer {
//        for (parameter_list.items) |*item| item.deinit(allocator);
//        parameter_list.deinit(allocator);
//    }
//
//    try parameter_list.append(allocator, .{
//        .name = duped_name,
//        .notification_change = notification_change,
//        .notification = @intCast(notification),
//        .access_list_change = access_list_change,
//        .access_list = access_list,
//    });
//
//    rpc.* = ExecutionRequest{ .soap = SoapBody{ .SetParameterAttributes = cwmpRPC.SetParameterAttributes{
//        .parameter_list = parameter_list,
//        .parameter_key = duped_key,
//    } } };
//
//    lua.newTable();
//    lua.pushFunction(zlua.wrap(setParameterAttributesGc));
//    lua.setField(-2, "__gc");
//    lua.setMetatable(-2);
//
//    return lua.yield(1);
//}
//
//fn setParameterAttributesMulti(lua: *Lua) !i32 {
//    if (!lua.isTable(1)) return error.ExpectedTable;
//    const parameter_key = try lua.toString(2);
//
//    const rpc = lua.newUserdata(ExecutionRequest);
//    errdefer lua.pop(1);
//
//    const allocator = lua.allocator();
//
//    const duped_key = try allocator.dupe(u8, parameter_key);
//    errdefer allocator.free(duped_key);
//
//    var parameter_list = std.ArrayList(cwmpModel.SetParameterAttributesStruct).empty;
//    errdefer {
//        for (parameter_list.items) |*item| item.deinit(allocator);
//        parameter_list.deinit(allocator);
//    }
//
//    const len = lua.lenRaw(1);
//    var i: usize = 1;
//    while (i <= len) : (i += 1) {
//        lua.pushInteger(@intCast(i));
//        _ = lua.getTable(1);
//
//        if (!lua.isTable(-1)) {
//            lua.pop(1);
//            return error.ExpectedTable;
//        }
//
//        lua.pushInteger(1);
//        _ = lua.getTable(-2);
//        const name = try lua.toString(-1);
//        lua.pop(1);
//
//        lua.pushInteger(2);
//        _ = lua.getTable(-2);
//        const notification_change = lua.toBoolean(-1);
//        lua.pop(1);
//
//        lua.pushInteger(3);
//        _ = lua.getTable(-2);
//        const notification = try lua.toInteger(-1);
//        lua.pop(1);
//
//        lua.pushInteger(4);
//        _ = lua.getTable(-2);
//        const access_list_change = lua.toBoolean(-1);
//        lua.pop(1);
//
//        lua.pushInteger(5);
//        _ = lua.getTable(-2);
//        if (!lua.isTable(-1)) {
//            lua.pop(1);
//            return error.ExpectedTable;
//        }
//
//        var access_list = std.ArrayList([]const u8).empty;
//        errdefer {
//            for (access_list.items) |item| allocator.free(item);
//            access_list.deinit(allocator);
//        }
//
//        const access_len = lua.lenRaw(-1);
//        var j: usize = 1;
//        while (j <= access_len) : (j += 1) {
//            lua.pushInteger(@intCast(j));
//            _ = lua.getTable(-2);
//            const item_str = try lua.toString(-1);
//            const duped_item = try allocator.dupe(u8, item_str);
//            access_list.append(allocator, duped_item) catch |err| {
//                allocator.free(duped_item);
//                return err;
//            };
//            lua.pop(1);
//        }
//
//        lua.pop(1); // pop access_list table
//
//        const duped_name = try allocator.dupe(u8, name);
//        errdefer allocator.free(duped_name);
//
//        parameter_list.append(allocator, .{
//            .name = duped_name,
//            .notification_change = notification_change,
//            .notification = @intCast(notification),
//            .access_list_change = access_list_change,
//            .access_list = access_list,
//        }) catch |err| {
//            allocator.free(duped_name);
//            for (access_list.items) |item| allocator.free(item);
//            access_list.deinit(allocator);
//            return err;
//        };
//
//        lua.pop(1); // pop attr table
//    }
//
//    rpc.* = ExecutionRequest{ .soap = SoapBody{ .SetParameterAttributes = cwmpRPC.SetParameterAttributes{
//        .parameter_list = parameter_list,
//        .parameter_key = duped_key,
//    } } };
//
//    lua.newTable();
//    lua.pushFunction(zlua.wrap(setParameterAttributesGc));
//    lua.setField(-2, "__gc");
//    lua.setMetatable(-2);
//
//    return lua.yield(1);
//}
//
//fn downloadGc(lua: *Lua) i32 {
//    const allocator = lua.allocator();
//    const rpc = lua.toUserdata(ExecutionRequest, 1) catch return 0;
//    switch (rpc.soap) {
//        .Download => |*dl| {
//            allocator.free(dl.command_key);
//            allocator.free(dl.file_type);
//            allocator.free(dl.url);
//            allocator.free(dl.username);
//            allocator.free(dl.password);
//            allocator.free(dl.target_file_name);
//            allocator.free(dl.success_url);
//            allocator.free(dl.failure_url);
//        },
//        else => {},
//    }
//    return 0;
//}
//
//fn download(lua: *Lua) !i32 {
//    const command_key = try lua.toString(1);
//    const file_type = try lua.toString(2);
//    const url = try lua.toString(3);
//    const username = try lua.toString(4);
//    const password = try lua.toString(5);
//    const file_size = try lua.toInteger(6);
//    const target_file_name = try lua.toString(7);
//    const delay_seconds = try lua.toInteger(8);
//    const success_url = try lua.toString(9);
//    const failure_url = try lua.toString(10);
//
//    const rpc = lua.newUserdata(ExecutionRequest);
//    errdefer lua.pop(1);
//
//    const allocator = lua.allocator();
//
//    const duped_command_key = try allocator.dupe(u8, command_key);
//    errdefer allocator.free(duped_command_key);
//    const duped_file_type = try allocator.dupe(u8, file_type);
//    errdefer allocator.free(duped_file_type);
//    const duped_url = try allocator.dupe(u8, url);
//    errdefer allocator.free(duped_url);
//    const duped_username = try allocator.dupe(u8, username);
//    errdefer allocator.free(duped_username);
//    const duped_password = try allocator.dupe(u8, password);
//    errdefer allocator.free(duped_password);
//    const duped_target_file_name = try allocator.dupe(u8, target_file_name);
//    errdefer allocator.free(duped_target_file_name);
//    const duped_success_url = try allocator.dupe(u8, success_url);
//    errdefer allocator.free(duped_success_url);
//    const duped_failure_url = try allocator.dupe(u8, failure_url);
//    errdefer allocator.free(duped_failure_url);
//
//    rpc.* = ExecutionRequest{ .soap = SoapBody{ .Download = cwmpRPC.Download{
//        .command_key = duped_command_key,
//        .file_type = duped_file_type,
//        .url = duped_url,
//        .username = duped_username,
//        .password = duped_password,
//        .file_size = @intCast(file_size),
//        .target_file_name = duped_target_file_name,
//        .delay_seconds = @intCast(delay_seconds),
//        .success_url = duped_success_url,
//        .failure_url = duped_failure_url,
//    } } };
//
//    lua.newTable();
//    lua.pushFunction(zlua.wrap(downloadGc));
//    lua.setField(-2, "__gc");
//    lua.setMetatable(-2);
//
//    return lua.yield(1);
//}
//
pub fn pushResponse(lua: *Lua, body: SoapBody) !i32 {
    switch (body) {
        .GetRPCMethodsResponse => |rpc| {
            lua.newTable();
            for (rpc.method_list.items, 1..) |method, i| {
                lua.pushInteger(@intCast(i));
                _ = lua.pushString(method);
                lua.setTable(-3);
            }
            return 1;
        },
        .GetParameterValuesResponse => |rpc| {
            lua.newTable();
            for (rpc.parameter_list.parameters.items, 1..) |param, i| {
                lua.pushInteger(@intCast(i));
                lua.newTable();
                _ = lua.pushString(param.name);
                lua.setField(-2, "name");
                _ = lua.pushString(param.value.content);
                lua.setField(-2, "value");
                if (param.value.type) |t| {
                    _ = lua.pushString(t);
                    lua.setField(-2, "type");
                } else {
                    lua.pushNil();
                    lua.setField(-2, "type");
                }
                lua.setTable(-3);
            }
            return 1;
        },
        .SetParameterValuesResponse => |rpc| {
            lua.pushInteger(@intCast(rpc.status));
            return 1;
        },
        .AddObjectResponse => |rpc| {
            lua.newTable();
            lua.pushInteger(@intCast(rpc.instance_number));
            lua.setField(-2, "instance_number");
            lua.pushInteger(@intCast(rpc.status));
            lua.setField(-2, "status");
            return 1;
        },
        .DeleteObjectResponse => |rpc| {
            lua.pushInteger(@intCast(rpc.status));
            return 1;
        },
        .ScheduleInformResponse => {
            lua.newTable();
            return 1;
        },
        .SetParameterAttributesResponse => |rpc| {
            lua.pushInteger(@intCast(rpc.status));
            return 1;
        },
        .GetParameterNamesResponse => |rpc| {
            lua.newTable();
            for (rpc.parameter_list.items, 1..) |param, i| {
                lua.pushInteger(@intCast(i));
                lua.newTable();
                _ = lua.pushString(param.name);
                lua.setField(-2, "name");
                lua.pushBoolean(param.writable);
                lua.setField(-2, "writable");
                lua.setTable(-3);
            }
            return 1;
        },
        .GetParameterAttributesResponse => |rpc| {
            lua.newTable();
            for (rpc.parameter_list.items, 1..) |param, i| {
                lua.pushInteger(@intCast(i));
                lua.newTable();
                _ = lua.pushString(param.name);
                lua.setField(-2, "name");
                lua.pushInteger(@intCast(param.notification));
                lua.setField(-2, "notification");
                lua.newTable();
                for (param.access_list.items, 1..) |access, j| {
                    lua.pushInteger(@intCast(j));
                    _ = lua.pushString(access);
                    lua.setTable(-3);
                }
                lua.setField(-2, "access_list");
                lua.setTable(-3);
            }
            return 1;
        },
        .DownloadResponse => |rpc| {
            lua.newTable();
            lua.pushInteger(@intCast(rpc.status));
            lua.setField(-2, "status");
            _ = lua.pushString(rpc.start_time);
            lua.setField(-2, "start_time");
            _ = lua.pushString(rpc.complete_time);
            lua.setField(-2, "complete_time");
            return 1;
        },
        else => return error.UnexpectedBody,
    }
}
//
///// Push a successful result onto the stack using pushResponse and a nil error.
///// Returns the total number of values pushed so it can be passed to resumeThread.
pub fn pushResult(lua: *Lua, body: SoapBody) !i32 {
    const n = try pushResponse(lua, body);
    lua.pushNil();
    return n + 1;
}
//
///// Push an error result onto the stack (nil, error_table) for SOAP Faults.
///// The error table contains:
/////   - error_message: string (the faultstring)
/////   - soap_error: table with faultcode, faultstring, and optional CWMP fault_code/fault_string
///// Returns the total number of values pushed so it can be passed to resumeThread.
pub fn pushError(lua: *Lua, body: SoapBody) i32 {
    lua.pushNil();
    switch (body) {
        .Fault => |fault| {
            lua.newTable();

            _ = lua.pushString(fault.faultstring);
            lua.setField(-2, "error_message");

            lua.newTable();
            _ = lua.pushString(fault.faultcode);
            lua.setField(-2, "faultcode");
            _ = lua.pushString(fault.faultstring);
            lua.setField(-2, "faultstring");

            if (fault.detail) |d| {
                lua.pushInteger(@intCast(d.fault_code));
                lua.setField(-2, "fault_code");
                _ = lua.pushString(d.fault_string);
                lua.setField(-2, "fault_string");
            }

            lua.setField(-2, "soap_error");
        },
        else => {
            _ = lua.pushString("unexpected response");
        },
    }
    return 2;
}
//
///// Push a simple error result onto the stack (nil, error_string).
///// Use this for non-SOAP errors like network timeouts.
///// Returns the total number of values pushed so it can be passed to resumeThread.
pub fn pushErrorMessage(lua: *Lua, err: []const u8) i32 {
    lua.pushNil();
    _ = lua.pushString(err);
    return 2;
}

//test "lua getParameterValues" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const thread = lua.newThread();
//    thread.openBase();
//
//    _ = try thread.loadString(
//        \\ local gateway = getParameterValues("Internet.Gateway.")
//    );
//
//    _ = try thread.resumeThread(0);
//
//    const user_data = try thread.toUserdata(ExecutionRequest, -1);
//    switch (user_data.soap) {
//        .GetParameterValues => |gpv| {
//            try std.testing.expectEqualStrings("Internet.Gateway.", gpv.parameter_names.items[0]);
//        },
//        else => return error.UnexpectedBody,
//    }
//}
//
//test "lua setParameterValues" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const thread = lua.newThread();
//    thread.openBase();
//
//    _ = try thread.loadString(
//        \\ setParameterValues("Device.ManagementServer.URL", "http://acs.example.com", "my-key")
//    );
//
//    _ = try thread.resumeThread(0);
//
//    const user_data = try thread.toUserdata(ExecutionRequest, -1);
//    switch (user_data.soap) {
//        .SetParameterValues => |spv| {
//            try std.testing.expectEqualStrings("Device.ManagementServer.URL", spv.parameter_list.parameters.items[0].name);
//            try std.testing.expectEqualStrings("http://acs.example.com", spv.parameter_list.parameters.items[0].value.content);
//            try std.testing.expectEqualStrings("my-key", spv.parameter_key);
//        },
//        else => return error.UnexpectedBody,
//    }
//}
//
//test "lua addObject" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const thread = lua.newThread();
//    thread.openBase();
//
//    _ = try thread.loadString(
//        \\ addObject("InternetGatewayDevice.LANDevice.1.", "add-key")
//    );
//
//    _ = try thread.resumeThread(0);
//
//    const user_data = try thread.toUserdata(ExecutionRequest, -1);
//    switch (user_data.soap) {
//        .AddObject => |ao| {
//            try std.testing.expectEqualStrings("InternetGatewayDevice.LANDevice.1.", ao.object_name);
//            try std.testing.expectEqualStrings("add-key", ao.parameter_key);
//        },
//        else => return error.UnexpectedBody,
//    }
//}
//
//test "lua getParameterValuesMulti" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const thread = lua.newThread();
//    thread.openBase();
//
//    _ = try thread.loadString(
//        \\ local gateway = getParameterValuesMulti({"Internet.Gateway.", "Device.A."})
//    );
//
//    _ = try thread.resumeThread(0);
//
//    const user_data = try thread.toUserdata(ExecutionRequest, -1);
//    switch (user_data.soap) {
//        .GetParameterValues => |gpv| {
//            try std.testing.expectEqual(2, gpv.parameter_names.items.len);
//            try std.testing.expectEqualStrings("Internet.Gateway.", gpv.parameter_names.items[0]);
//            try std.testing.expectEqualStrings("Device.A.", gpv.parameter_names.items[1]);
//        },
//        else => return error.UnexpectedBody,
//    }
//}
//
//test "lua setParameterValuesMulti" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const thread = lua.newThread();
//    thread.openBase();
//
//    _ = try thread.loadString(
//        \\ setParameterValuesMulti({
//        \\   {"Device.ManagementServer.URL", "http://acs.example.com"},
//        \\   {"Device.A", "value2"}
//        \\ }, "my-key")
//    );
//
//    _ = try thread.resumeThread(0);
//
//    const user_data = try thread.toUserdata(ExecutionRequest, -1);
//    switch (user_data.soap) {
//        .SetParameterValues => |spv| {
//            try std.testing.expectEqual(2, spv.parameter_list.parameters.items.len);
//            try std.testing.expectEqualStrings("Device.ManagementServer.URL", spv.parameter_list.parameters.items[0].name);
//            try std.testing.expectEqualStrings("http://acs.example.com", spv.parameter_list.parameters.items[0].value.content);
//            try std.testing.expectEqualStrings("Device.A", spv.parameter_list.parameters.items[1].name);
//            try std.testing.expectEqualStrings("value2", spv.parameter_list.parameters.items[1].value.content);
//            try std.testing.expectEqualStrings("my-key", spv.parameter_key);
//        },
//        else => return error.UnexpectedBody,
//    }
//}
//
//test "lua deleteObject" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const thread = lua.newThread();
//    thread.openBase();
//
//    _ = try thread.loadString(
//        \\ deleteObject("InternetGatewayDevice.WANDevice.1.", "del-key")
//    );
//
//    _ = try thread.resumeThread(0);
//
//    const user_data = try thread.toUserdata(ExecutionRequest, -1);
//    switch (user_data.soap) {
//        .DeleteObject => |dobj| {
//            try std.testing.expectEqualStrings("InternetGatewayDevice.WANDevice.1.", dobj.object_name);
//            try std.testing.expectEqualStrings("del-key", dobj.parameter_key);
//        },
//        else => return error.UnexpectedBody,
//    }
//}
//
//test "lua pushResponse GetRPCMethodsResponse" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    var method_list = std.ArrayList([]const u8).empty;
//    try method_list.append(std.testing.allocator, try std.testing.allocator.dupe(u8, "GetRPCMethods"));
//    defer {
//        for (method_list.items) |item| std.testing.allocator.free(item);
//        method_list.deinit(std.testing.allocator);
//    }
//
//    const body = SoapBody{ .GetRPCMethodsResponse = .{ .method_list = method_list } };
//    const n = try pushResponse(lua, body);
//    try std.testing.expectEqual(@as(i32, 1), n);
//
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.table);
//    lua.pushInteger(1);
//    _ = lua.getTable(-2);
//    const method = try lua.toString(-1);
//    try std.testing.expectEqualStrings("GetRPCMethods", method);
//    lua.pop(1);
//}
//
//test "lua pushResponse GetParameterValuesResponse" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    var parameters = std.ArrayList(cwmpModel.ParameterValueStruct).empty;
//    try parameters.append(std.testing.allocator, .{
//        .name = try std.testing.allocator.dupe(u8, "Device.A"),
//        .value = .{ .content = try std.testing.allocator.dupe(u8, "value2"), .type = null },
//    });
//    defer {
//        for (parameters.items) |item| {
//            std.testing.allocator.free(item.name);
//            std.testing.allocator.free(item.value.content);
//            if (item.value.type) |t| std.testing.allocator.free(t);
//        }
//        parameters.deinit(std.testing.allocator);
//    }
//
//    const body = SoapBody{ .GetParameterValuesResponse = .{ .parameter_list = .{ .parameters = parameters } } };
//    const n = try pushResponse(lua, body);
//    try std.testing.expectEqual(@as(i32, 1), n);
//
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.table);
//    lua.pushInteger(1);
//    _ = lua.getTable(-2);
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.table);
//    _ = lua.getField(-1, "name");
//    const name = try lua.toString(-1);
//    try std.testing.expectEqualStrings("Device.A", name);
//    lua.pop(1);
//    _ = lua.getField(-1, "value");
//    const value = try lua.toString(-1);
//    try std.testing.expectEqualStrings("value2", value);
//    lua.pop(1);
//    _ = lua.getField(-1, "type");
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.nil);
//    lua.pop(1);
//    lua.pop(1);
//}
//
//test "lua pushResponse SetParameterValuesResponse" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const body = SoapBody{ .SetParameterValuesResponse = .{ .status = 1 } };
//    const n = try pushResponse(lua, body);
//    try std.testing.expectEqual(@as(i32, 1), n);
//
//    const status = try lua.toInteger(-1);
//    try std.testing.expectEqual(@as(zlua.Integer, 1), status);
//}
//
//test "lua pushResponse AddObjectResponse" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const body = SoapBody{ .AddObjectResponse = .{ .instance_number = 5, .status = 0 } };
//    const n = try pushResponse(lua, body);
//    try std.testing.expectEqual(@as(i32, 1), n);
//
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.table);
//    _ = lua.getField(-1, "instance_number");
//    const instance_number = try lua.toInteger(-1);
//    try std.testing.expectEqual(@as(zlua.Integer, 5), instance_number);
//    lua.pop(1);
//    _ = lua.getField(-1, "status");
//    const status = try lua.toInteger(-1);
//    try std.testing.expectEqual(@as(zlua.Integer, 0), status);
//    lua.pop(1);
//}
//
//test "lua pushResponse DeleteObjectResponse" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const body = SoapBody{ .DeleteObjectResponse = .{ .status = 1 } };
//    const n = try pushResponse(lua, body);
//    try std.testing.expectEqual(@as(i32, 1), n);
//
//    const status = try lua.toInteger(-1);
//    try std.testing.expectEqual(@as(zlua.Integer, 1), status);
//}
//
//test "lua pushResult GetParameterValuesResponse" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    var parameters = std.ArrayList(cwmpModel.ParameterValueStruct).empty;
//    try parameters.append(std.testing.allocator, .{
//        .name = try std.testing.allocator.dupe(u8, "Device.A"),
//        .value = .{ .content = try std.testing.allocator.dupe(u8, "value2"), .type = null },
//    });
//    defer {
//        for (parameters.items) |item| {
//            std.testing.allocator.free(item.name);
//            std.testing.allocator.free(item.value.content);
//        }
//        parameters.deinit(std.testing.allocator);
//    }
//
//    const body = SoapBody{ .GetParameterValuesResponse = .{ .parameter_list = .{ .parameters = parameters } } };
//    const n = try pushResult(lua, body);
//    try std.testing.expectEqual(@as(i32, 2), n);
//
//    try std.testing.expect(lua.typeOf(-2) == zlua.LuaType.table);
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.nil);
//}
//
//test "lua pushError with SOAP Fault" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const body = SoapBody{ .Fault = .{
//        .faultcode = try std.testing.allocator.dupe(u8, "soap:Client"),
//        .faultstring = try std.testing.allocator.dupe(u8, "CWMP fault"),
//        .detail = .{
//            .fault_code = 9001,
//            .fault_string = try std.testing.allocator.dupe(u8, "Request denied"),
//        },
//    } };
//    defer {
//        var b = body;
//        switch (b) {
//            .Fault => |*f| f.deinit(std.testing.allocator),
//            else => {},
//        }
//    }
//
//    const n = pushError(lua, body);
//    try std.testing.expectEqual(@as(i32, 2), n);
//
//    try std.testing.expect(lua.typeOf(-2) == zlua.LuaType.nil);
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.table);
//
//    _ = lua.getField(-1, "error_message");
//    const error_message = try lua.toString(-1);
//    try std.testing.expectEqualStrings("CWMP fault", error_message);
//    lua.pop(1);
//
//    _ = lua.getField(-1, "soap_error");
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.table);
//
//    _ = lua.getField(-1, "faultcode");
//    const faultcode = try lua.toString(-1);
//    try std.testing.expectEqualStrings("soap:Client", faultcode);
//    lua.pop(1);
//
//    _ = lua.getField(-1, "faultstring");
//    const faultstring = try lua.toString(-1);
//    try std.testing.expectEqualStrings("CWMP fault", faultstring);
//    lua.pop(1);
//
//    _ = lua.getField(-1, "fault_code");
//    const fault_code = try lua.toInteger(-1);
//    try std.testing.expectEqual(@as(zlua.Integer, 9001), fault_code);
//    lua.pop(1);
//
//    _ = lua.getField(-1, "fault_string");
//    const fault_string = try lua.toString(-1);
//    try std.testing.expectEqualStrings("Request denied", fault_string);
//    lua.pop(2);
//}
//
//test "lua pushError with SOAP Fault without detail" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const body = SoapBody{ .Fault = .{
//        .faultcode = try std.testing.allocator.dupe(u8, "soap:Server"),
//        .faultstring = try std.testing.allocator.dupe(u8, "Internal Server Error"),
//        .detail = null,
//    } };
//    defer {
//        var b = body;
//        switch (b) {
//            .Fault => |*f| f.deinit(std.testing.allocator),
//            else => {},
//        }
//    }
//
//    const n = pushError(lua, body);
//    try std.testing.expectEqual(@as(i32, 2), n);
//
//    try std.testing.expect(lua.typeOf(-2) == zlua.LuaType.nil);
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.table);
//
//    _ = lua.getField(-1, "error_message");
//    const error_message = try lua.toString(-1);
//    try std.testing.expectEqualStrings("Internal Server Error", error_message);
//    lua.pop(1);
//
//    _ = lua.getField(-1, "soap_error");
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.table);
//
//    _ = lua.getField(-1, "faultcode");
//    const faultcode = try lua.toString(-1);
//    try std.testing.expectEqualStrings("soap:Server", faultcode);
//    lua.pop(1);
//
//    _ = lua.getField(-1, "fault_code");
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.nil);
//    lua.pop(2);
//}
//
//test "lua pushErrorMessage" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const n = pushErrorMessage(lua, "timeout");
//    try std.testing.expectEqual(@as(i32, 2), n);
//
//    try std.testing.expect(lua.typeOf(-2) == zlua.LuaType.nil);
//    const err = try lua.toString(-1);
//    try std.testing.expectEqualStrings("timeout", err);
//}
//
//test "lua scheduleInform" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const thread = lua.newThread();
//    thread.openBase();
//
//    _ = try thread.loadString(
//        \\ scheduleInform("my-cmd", 60)
//    );
//
//    _ = try thread.resumeThread(0);
//
//    const user_data = try thread.toUserdata(ExecutionRequest, -1);
//    switch (user_data.soap) {
//        .ScheduleInform => |si| {
//            try std.testing.expectEqualStrings("my-cmd", si.command_key);
//            try std.testing.expectEqual(@as(u32, 60), si.delay_seconds);
//        },
//        else => return error.UnexpectedBody,
//    }
//}
//
//test "lua getParameterNames" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const thread = lua.newThread();
//    thread.openBase();
//
//    _ = try thread.loadString(
//        \\ getParameterNames("Device.", true)
//    );
//
//    _ = try thread.resumeThread(0);
//
//    const user_data = try thread.toUserdata(ExecutionRequest, -1);
//    switch (user_data.soap) {
//        .GetParameterNames => |gpn| {
//            try std.testing.expectEqualStrings("Device.", gpn.parameter_path);
//            try std.testing.expectEqual(true, gpn.next_level);
//        },
//        else => return error.UnexpectedBody,
//    }
//}
//
//test "lua getParameterAttributes" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const thread = lua.newThread();
//    thread.openBase();
//
//    _ = try thread.loadString(
//        \\ getParameterAttributes("Device.A")
//    );
//
//    _ = try thread.resumeThread(0);
//
//    const user_data = try thread.toUserdata(ExecutionRequest, -1);
//    switch (user_data.soap) {
//        .GetParameterAttributes => |gpa| {
//            try std.testing.expectEqual(1, gpa.parameter_names.items.len);
//            try std.testing.expectEqualStrings("Device.A", gpa.parameter_names.items[0]);
//        },
//        else => return error.UnexpectedBody,
//    }
//}
//
//test "lua getParameterAttributesMulti" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const thread = lua.newThread();
//    thread.openBase();
//
//    _ = try thread.loadString(
//        \\ getParameterAttributesMulti({"Device.A", "Device.B"})
//    );
//
//    _ = try thread.resumeThread(0);
//
//    const user_data = try thread.toUserdata(ExecutionRequest, -1);
//    switch (user_data.soap) {
//        .GetParameterAttributes => |gpa| {
//            try std.testing.expectEqual(2, gpa.parameter_names.items.len);
//            try std.testing.expectEqualStrings("Device.A", gpa.parameter_names.items[0]);
//            try std.testing.expectEqualStrings("Device.B", gpa.parameter_names.items[1]);
//        },
//        else => return error.UnexpectedBody,
//    }
//}
//
//test "lua setParameterAttributes" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const thread = lua.newThread();
//    thread.openBase();
//
//    _ = try thread.loadString(
//        \\ setParameterAttributes("Device.B", true, 1, true, {"Subscriber"}, "spa-key")
//    );
//
//    _ = try thread.resumeThread(0);
//
//    const user_data = try thread.toUserdata(ExecutionRequest, -1);
//    switch (user_data.soap) {
//        .SetParameterAttributes => |spa| {
//            try std.testing.expectEqual(1, spa.parameter_list.items.len);
//            try std.testing.expectEqualStrings("Device.B", spa.parameter_list.items[0].name);
//            try std.testing.expectEqual(true, spa.parameter_list.items[0].notification_change);
//            try std.testing.expectEqual(@as(u32, 1), spa.parameter_list.items[0].notification);
//            try std.testing.expectEqual(true, spa.parameter_list.items[0].access_list_change);
//            try std.testing.expectEqual(1, spa.parameter_list.items[0].access_list.items.len);
//            try std.testing.expectEqualStrings("Subscriber", spa.parameter_list.items[0].access_list.items[0]);
//            try std.testing.expectEqualStrings("spa-key", spa.parameter_key);
//        },
//        else => return error.UnexpectedBody,
//    }
//}
//
//test "lua setParameterAttributesMulti" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const thread = lua.newThread();
//    thread.openBase();
//
//    _ = try thread.loadString(
//        \\ setParameterAttributesMulti({
//        \\   {"Device.X", true, 1, true, {"Subscriber"}},
//        \\   {"Device.Y", false, 0, false, {}}
//        \\ }, "multi-spa-key")
//    );
//
//    _ = try thread.resumeThread(0);
//
//    const user_data = try thread.toUserdata(ExecutionRequest, -1);
//    switch (user_data.soap) {
//        .SetParameterAttributes => |spa| {
//            try std.testing.expectEqual(2, spa.parameter_list.items.len);
//            try std.testing.expectEqualStrings("Device.X", spa.parameter_list.items[0].name);
//            try std.testing.expectEqual(true, spa.parameter_list.items[0].notification_change);
//            try std.testing.expectEqual(@as(u32, 1), spa.parameter_list.items[0].notification);
//            try std.testing.expectEqualStrings("Device.Y", spa.parameter_list.items[1].name);
//            try std.testing.expectEqual(false, spa.parameter_list.items[1].notification_change);
//            try std.testing.expectEqual(@as(u32, 0), spa.parameter_list.items[1].notification);
//            try std.testing.expectEqualStrings("multi-spa-key", spa.parameter_key);
//        },
//        else => return error.UnexpectedBody,
//    }
//}
//
//test "lua pushResponse ScheduleInformResponse" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const body = SoapBody{ .ScheduleInformResponse = .{} };
//    const n = try pushResponse(lua, body);
//    try std.testing.expectEqual(@as(i32, 1), n);
//
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.table);
//}
//
//test "lua pushResponse SetParameterAttributesResponse" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const body = SoapBody{ .SetParameterAttributesResponse = .{ .status = 1 } };
//    const n = try pushResponse(lua, body);
//    try std.testing.expectEqual(@as(i32, 1), n);
//
//    const status = try lua.toInteger(-1);
//    try std.testing.expectEqual(@as(zlua.Integer, 1), status);
//}
//
//test "lua pushResponse GetParameterNamesResponse" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    var parameter_list = std.ArrayList(cwmpModel.ParameterInfoStruct).empty;
//    try parameter_list.append(std.testing.allocator, .{ .name = try std.testing.allocator.dupe(u8, "Device.A"), .writable = true });
//    try parameter_list.append(std.testing.allocator, .{ .name = try std.testing.allocator.dupe(u8, "Device.B"), .writable = false });
//    defer {
//        for (parameter_list.items) |item| std.testing.allocator.free(item.name);
//        parameter_list.deinit(std.testing.allocator);
//    }
//
//    const body = SoapBody{ .GetParameterNamesResponse = .{ .parameter_list = parameter_list } };
//    const n = try pushResponse(lua, body);
//    try std.testing.expectEqual(@as(i32, 1), n);
//
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.table);
//    lua.pushInteger(1);
//    _ = lua.getTable(-2);
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.table);
//    _ = lua.getField(-1, "name");
//    const name = try lua.toString(-1);
//    try std.testing.expectEqualStrings("Device.A", name);
//    lua.pop(1);
//    _ = lua.getField(-1, "writable");
//    try std.testing.expectEqual(true, lua.toBoolean(-1));
//    lua.pop(1);
//    lua.pop(1);
//
//    lua.pushInteger(2);
//    _ = lua.getTable(-2);
//    _ = lua.getField(-1, "writable");
//    try std.testing.expectEqual(false, lua.toBoolean(-1));
//    lua.pop(2);
//}
//
//test "lua pushResponse GetParameterAttributesResponse" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    var access_list = std.ArrayList([]const u8).empty;
//    errdefer {
//        for (access_list.items) |item| std.testing.allocator.free(item);
//        access_list.deinit(std.testing.allocator);
//    }
//    try access_list.append(std.testing.allocator, try std.testing.allocator.dupe(u8, "Subscriber"));
//
//    var parameter_list = std.ArrayList(cwmpModel.ParameterAttributeStruct).empty;
//    try parameter_list.append(std.testing.allocator, .{
//        .name = try std.testing.allocator.dupe(u8, "Device.A"),
//        .notification = 1,
//        .access_list = access_list,
//    });
//    defer {
//        for (parameter_list.items) |*item| item.deinit(std.testing.allocator);
//        parameter_list.deinit(std.testing.allocator);
//    }
//
//    const body = SoapBody{ .GetParameterAttributesResponse = .{ .parameter_list = parameter_list } };
//    const n = try pushResponse(lua, body);
//    try std.testing.expectEqual(@as(i32, 1), n);
//
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.table);
//    lua.pushInteger(1);
//    _ = lua.getTable(-2);
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.table);
//    _ = lua.getField(-1, "name");
//    const name = try lua.toString(-1);
//    try std.testing.expectEqualStrings("Device.A", name);
//    lua.pop(1);
//    _ = lua.getField(-1, "notification");
//    const notification = try lua.toInteger(-1);
//    try std.testing.expectEqual(@as(zlua.Integer, 1), notification);
//    lua.pop(1);
//    _ = lua.getField(-1, "access_list");
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.table);
//    lua.pushInteger(1);
//    _ = lua.getTable(-2);
//    const access = try lua.toString(-1);
//    try std.testing.expectEqualStrings("Subscriber", access);
//    lua.pop(3);
//}
//
//test "lua download" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const thread = lua.newThread();
//    thread.openBase();
//
//    _ = try thread.loadString(
//        \\ download("dl-key", "1 Firmware Upgrade Image", "http://example.com/fw.bin", "admin", "pass", 1024, "fw.bin", 10, "http://ok", "http://fail")
//    );
//
//    _ = try thread.resumeThread(0);
//
//    const user_data = try thread.toUserdata(ExecutionRequest, -1);
//    switch (user_data.soap) {
//        .Download => |dl| {
//            try std.testing.expectEqualStrings("dl-key", dl.command_key);
//            try std.testing.expectEqualStrings("1 Firmware Upgrade Image", dl.file_type);
//            try std.testing.expectEqualStrings("http://example.com/fw.bin", dl.url);
//            try std.testing.expectEqualStrings("admin", dl.username);
//            try std.testing.expectEqualStrings("pass", dl.password);
//            try std.testing.expectEqual(@as(u32, 1024), dl.file_size);
//            try std.testing.expectEqualStrings("fw.bin", dl.target_file_name);
//            try std.testing.expectEqual(@as(u32, 10), dl.delay_seconds);
//            try std.testing.expectEqualStrings("http://ok", dl.success_url);
//            try std.testing.expectEqualStrings("http://fail", dl.failure_url);
//        },
//        else => return error.UnexpectedBody,
//    }
//}
//
//test "lua pushResponse DownloadResponse" {
//    var lua = try initLua(std.testing.allocator);
//    defer lua.deinit();
//
//    const body = SoapBody{ .DownloadResponse = .{
//        .status = 0,
//        .start_time = "2024-01-15T10:30:00",
//        .complete_time = "2024-01-15T10:35:00",
//    } };
//    const n = try pushResponse(lua, body);
//    try std.testing.expectEqual(@as(i32, 1), n);
//
//    try std.testing.expect(lua.typeOf(-1) == zlua.LuaType.table);
//    _ = lua.getField(-1, "status");
//    const status = try lua.toInteger(-1);
//    try std.testing.expectEqual(@as(zlua.Integer, 0), status);
//    lua.pop(1);
//    _ = lua.getField(-1, "start_time");
//    const start_time = try lua.toString(-1);
//    try std.testing.expectEqualStrings("2024-01-15T10:30:00", start_time);
//    lua.pop(1);
//    _ = lua.getField(-1, "complete_time");
//    const complete_time = try lua.toString(-1);
//    try std.testing.expectEqualStrings("2024-01-15T10:35:00", complete_time);
//    lua.pop(1);
//}
