const std = @import("std");
const lua = @import("lua");
const zlua = @import("zlua");
const cwmp = @import("cwmp");
const soap = @import("soap");
const xml = @import("xml");
const log = std.log.scoped(.server);

const LISTEN_ADDR = "127.0.0.1";
const LISTEN_PORT = 8080;

const SessionState = struct {
    initialized: bool = false,
    negotiated_version: ?cwmp.Version = null,
    device_id: ?cwmp.cwmpModel.DeviceId = null,
};

fn handleStream(io: std.Io, stream: std.Io.net.Stream) void {
    _ = innerHandle(io, stream) catch {
        std.debug.print("Failed inner handle", .{});
    };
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

    soap.serializeSoapEnvelope(&xml_writer, env) catch |err| {
        log.err("failed to serialize envelope: {}", .{err});
        return;
    };

    req.respond(bytes.written(), .{ .status = .ok }) catch |err| {
        log.err("failed to respond: {}", .{err});
    };
}

fn negotiateVersion(supported_versions_str: []const u8, envelope_version: ?cwmp.Version) ?cwmp.Version {
    const server_supported = [_]cwmp.Version{ .@"1_2", .@"1_1", .@"1_0" };

    var it = std.mem.splitScalar(u8, supported_versions_str, ',');
    while (it.next()) |part| {
        const trimmed = std.mem.trim(u8, part, " ");
        for (server_supported) |sv| {
            const version_str = switch (sv) {
                .@"1_0" => "1-0",
                .@"1_1" => "1-1",
                .@"1_2" => "1-2",
            };
            if (std.mem.eql(u8, trimmed, version_str)) {
                return sv;
            }
        }
    }

    return envelope_version;
}

fn initializeSessionFromInform(envelope: *soap.Envelope, session: *SessionState) void {
    for (envelope.headers.items) |header| {
        switch (header) {
            .SupportedCwmpVersions => |scv| {
                session.negotiated_version = negotiateVersion(scv.value, envelope.cwmp_version);
            },
            else => {},
        }
    }

    if (session.negotiated_version == null) {
        session.negotiated_version = envelope.cwmp_version;
    }

    if (envelope.body) |body| {
        switch (body) {
            .Inform => |inform| {
                session.device_id = inform.device_id;
            },
            else => {},
        }
    }

    session.initialized = true;
}

fn innerHandle(io: std.Io, stream: std.Io.net.Stream) !void {
    defer stream.close(io);

    var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    var read_buffer: [4096]u8 = undefined;
    var write_buffer: [4096]u8 = undefined;
    var reader = stream.reader(io, &read_buffer);
    var writer = stream.writer(io, &write_buffer);

    var http_server = std.http.Server.init(&reader.interface, &writer.interface);

    var vm = lua.initLua(allocator) catch {
        std.debug.print("Failed to initialize luajit.", .{});
        return;
    };
    defer vm.deinit();

    // We want to have control over the execution that takes
    // place inside lua, i.e yield the control over to zig on
    // certain function invocation. Returning control over to zig
    //  is possible by executing the script inside a lua thread.
    const thread = vm.newThread();

    const script =
        \\ local response, err = getParameterNames("Device.", true)
        \\     for i, v in ipairs(response) do
        \\         print("FIRST  [" .. i .. "] " .. v.name .. " writable=" .. tostring(v.writable))
        \\     end
        \\ local response, err = getParameterNames("Device.", true)
        \\     for i, v in ipairs(response) do
        \\         print("SECOND  [" .. i .. "] " .. v.name .. " writable=" .. tostring(v.writable))
        \\     end
    ;

    // this does not start execution.
    thread.loadString(script) catch {
        std.debug.print("Failed to load string.", .{});
        return;
    };

    // this state ensures that CPE has sent a Inform before transaction begins
    // we also hold the session id and cwmp version which we will use throughout the lifetime
    // of this TCP connection.
    var session: SessionState = .{};

    var req = http_server.receiveHead() catch |err| switch (err) {
        error.HttpConnectionClosing => return,
        else => return,
    };

    var buffer: [16384]u8 = undefined;
    const body_reader = http_server.reader.bodyReader(&buffer, req.head.transfer_encoding, req.head.content_length);
    var envelope = soap.deserializeSoapEnvelope(allocator, body_reader) catch |err| {
        log.err("failed to deserialize SOAP envelope: {}", .{err});
        req.respond("Invalid SOAP request", .{ .status = .bad_request }) catch {};
        return;
    };
    defer envelope.deinit();

    const is_inform = if (envelope.body) |body| switch (body) {
        .Inform => true,
        else => false,
    } else false;

    if (!is_inform) {
        req.respond("Session not initialized. First request must be Inform.", .{ .status = .bad_request }) catch {};
        return;
    }

    initializeSessionFromInform(&envelope, &session);
    sendSoapResponse(&req, allocator, soap.SoapBody{
        .InformResponse = .{ .max_envelopes = 1 },
    }, session.negotiated_version);


    // we can start provisioning now that session has been initialized.
    var status = thread.resumeThread(0) catch {
        std.debug.print("Failed to resume thread.", .{});
        return;
    };

    if (status != .yield) return;

    provision: while (status == .yield) {
        // Wait for the CPE's empty POST signaling readiness for the next RPC.
        // TODO : i can't find anything about this on the broadband spec
        // need test this with huawei, nokia & zte for confirmation
        var next_req = http_server.receiveHead() catch |err| switch (err) {
            error.HttpConnectionClosing => return,
            else => return,
        };

        // lua coroutine must only yield ExecutionRequest (a CWMP RPC to send or request for IO i.e HTTP request in the future).
        if (thread.typeOf(-1) != zlua.LuaType.userdata) {
            log.err("unexpected yield type", .{});
            return;
        }

        const exec_req = thread.toUserdata(lua.ExecutionRequest, -1) catch {
            log.err("failed to get userdata", .{});
            return;
        };
        const rpc_body = switch (exec_req.*) {
            .soap => |rpc| rpc,
        };

        sendSoapResponse(&next_req, allocator, rpc_body, session.negotiated_version);

        // here we received post request from CPE which carries the RPC response (ik i was confused too).
        var cpe_req = http_server.receiveHead() catch |err| switch (err) {
            error.HttpConnectionClosing => return,
            else => return,
        };

        var cpe_buffer: [16384]u8 = undefined;
        const cpe_body_reader = http_server.reader.bodyReader(&cpe_buffer, cpe_req.head.transfer_encoding, cpe_req.head.content_length);
        var cpe_envelope = soap.deserializeSoapEnvelope(allocator, cpe_body_reader) catch |err| {
            log.err("failed to deserialize CPE response: {}", .{err});
            break :provision;
        };
        defer cpe_envelope.deinit();

        // pushing the CPE's response onto the Lua thread's stack ( we don't run anything on the main stack )
        var n_results: i32 = 0;
        if (cpe_envelope.body) |body| {
            n_results = switch (body) {
                .Fault => lua.pushError(thread, body),
                else => lua.pushResult(thread, body) catch {
                    log.err("failed to push result to lua", .{});
                    break :provision;
                },
            };
        }

        // resume the Lua thread with the CPE's response so it can continue.
        status = thread.resumeThread(n_results) catch {
            log.err("failed to resume thread", .{});
            break :provision;
        };

        // If Lua finished (no more RPCs to send), respond to the CPE's
        // last POST with an empty body to signal session end.
        if (status != .yield) {
            cpe_req.respond("", .{ .status = .ok }) catch {};
        }
    }
}

pub fn startServer(io: std.Io) !void {
    log.info("Listening on http://{s}:{d}", .{ LISTEN_ADDR, LISTEN_PORT });

    const addr = std.Io.net.IpAddress.parseIp4(LISTEN_ADDR, LISTEN_PORT) catch unreachable;
    var server = try addr.listen(io, .{ .reuse_address = true });
    defer server.deinit(io);

    var group: std.Io.Group = .init;
    defer group.cancel(io);

    while (true) {
        const stream = try server.accept(io);
        group.async(io, handleStream, .{ io, stream });
    }

    try group.await(io);
}
