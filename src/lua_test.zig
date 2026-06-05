const std = @import("std");
const zlua = @import("zlua");
const soap = @import("soap");
const cwmp = @import("cwmp");
const lua = @import("lua");

const Lua = zlua.Lua;

pub fn main(_: std.process.Init) !void {
}
//pub fn main(init: std.process.Init) !void {
//    const allocator = std.heap.page_allocator;
//    const stdout = std.Io.File.stdout();
//
//    var vm = try lua.initLua(allocator);
//    defer vm.deinit();
//
//    const thread = vm.newThread();
//    thread.openBase();
//
//    const script =
//        \\ print("=== Lua script start ===")
//        \\ 
//        \\ local vals, err = getParameterValues("InternetGatewayDevice.DeviceInfo.SerialNumber")
//        \\ if err then
//        \\     print("GPV failed: " .. err)
//        \\ else
//        \\     for i, v in ipairs(vals) do
//        \\         print("  [" .. i .. "] " .. v.name .. " = " .. v.value .. " (type: " .. tostring(v.type) .. ")")
//        \\     end
//        \\ end
//        \\ 
//        \\ local vals2, err2 = getParameterValuesMulti({"Device.A.", "Device.B."})
//        \\ if err2 then
//        \\     print("GPVM failed: " .. err2)
//        \\ else
//        \\     for i, v in ipairs(vals2) do
//        \\         print("  [" .. i .. "] " .. v.name .. " = " .. v.value)
//        \\     end
//        \\ end
//        \\ 
//        \\ local status, err3 = setParameterValues("InternetGatewayDevice.ManagementServer.URL", "http://acs.example.com", "my-key")
//        \\ if err3 then
//        \\     print("SPV failed: " .. err3.error_message)
//        \\     print("  faultcode: " .. err3.soap_error.faultcode)
//        \\     print("  faultstring: " .. err3.soap_error.faultstring)
//        \\     if err3.soap_error.fault_code then
//        \\         print("  cwmp fault_code: " .. err3.soap_error.fault_code)
//        \\         print("  cwmp fault_string: " .. err3.soap_error.fault_string)
//        \\     end
//        \\ else
//        \\     print("SPV status: " .. status)
//        \\ end
//        \\ 
//        \\ local status2, err4 = setParameterValuesMulti({
//        \\     {"Device.X", "val1"},
//        \\     {"Device.Y", "val2"}
//        \\ }, "multi-key")
//        \\ if err4 then
//        \\     print("SPVM failed: " .. err4.error_message)
//        \\     print("  faultcode: " .. err4.soap_error.faultcode)
//        \\ else
//        \\     print("SPVM status: " .. status2)
//        \\ end
//        \\ 
//        \\ local result, err5 = addObject("InternetGatewayDevice.WANDevice.1.WANConnectionDevice.", "add-key")
//        \\ if err5 then
//        \\     print("AO failed: " .. err5.error_message)
//        \\     print("  faultcode: " .. err5.soap_error.faultcode)
//        \\     if err5.soap_error.fault_code then
//        \\         print("  cwmp fault_code: " .. err5.soap_error.fault_code)
//        \\     end
//        \\ else
//        \\     print("AO instance: " .. result.instance_number .. " status: " .. result.status)
//        \\ end
//        \\ 
//        \\ local status3, err6 = deleteObject("InternetGatewayDevice.WANDevice.1.WANConnectionDevice.2.", "del-key")
//        \\ if err6 then
//        \\     print("DO failed: " .. err6)
//        \\ else
//        \\     print("DO status: " .. status3)
//        \\ end
//        \\ 
//        \\ local si_result, err7 = scheduleInform("my-cmd", 60)
//        \\ if err7 then
//        \\     print("SI failed: " .. err7)
//        \\ else
//        \\     print("SI result: OK")
//        \\ end
//        \\ 
//        \\ local gpn_result, err8 = getParameterNames("Device.", true)
//        \\ if err8 then
//        \\     print("GPN failed: " .. err8)
//        \\ else
//        \\     for i, v in ipairs(gpn_result) do
//        \\         print("  [" .. i .. "] " .. v.name .. " writable=" .. tostring(v.writable))
//        \\     end
//        \\ end
//        \\ 
//        \\ local gpa_result, err9 = getParameterAttributes("Device.A")
//        \\ if err9 then
//        \\     print("GPA failed: " .. err9)
//        \\ else
//        \\     for i, v in ipairs(gpa_result) do
//        \\         print("  [" .. i .. "] " .. v.name .. " notification=" .. v.notification)
//        \\     end
//        \\ end
//        \\ 
//        \\ local spa_status, err10 = setParameterAttributes("Device.B", true, 1, true, {"Subscriber"}, "spa-key")
//        \\ if err10 then
//        \\     print("SPA failed: " .. err10)
//        \\ else
//        \\     print("SPA status: " .. spa_status)
//        \\ end
//        \\ 
//        \\ local dl_result, err11 = download("dl-key", "1 Firmware Upgrade Image", "http://example.com/fw.bin", "admin", "pass", 1024, "fw.bin", 10, "http://ok", "http://fail")
//        \\ if err11 then
//        \\     print("DL failed: " .. err11)
//        \\ else
//        \\     print("DL status: " .. dl_result.status .. " start: " .. dl_result.start_time .. " complete: " .. dl_result.complete_time)
//        \\ end
//        \\ 
//        \\ print("=== Lua script done ===")
//    ;
//
//    try thread.loadString(script);
//
//    var status = try thread.resumeThread(0);
//
//    while (status == .yield) {
//        if (thread.typeOf(-1) != zlua.LuaType.userdata) {
//            try stdout.writeStreamingAll(init.io, "[host] unexpected yield value type: {}\n"); // Note: format strings need different handling
//            return error.UnexpectedYield;
//        }
//
//        const body = try thread.toUserdata(soap.SoapBody, -1);
//        switch (body.*) {
//            .GetParameterValues => |gpv| {
//                // Use std.debug.print or format to buffer first, then writeStreamingAll
//                var buf: [256]u8 = undefined;
//                const msg = try std.fmt.bufPrint(&buf, "[host] GetParameterValues:", .{});
//                try stdout.writeStreamingAll(init.io, msg);
//                for (gpv.parameter_names.items) |name| {
//                    const part = try std.fmt.bufPrint(&buf, " {s}", .{name});
//                    try stdout.writeStreamingAll(init.io, part);
//                }
//                try stdout.writeStreamingAll(init.io, "\n");
//
//                var params = std.ArrayList(cwmp.cwmpModel.ParameterValueStruct).empty;
//                for (gpv.parameter_names.items) |name| {
//                    try params.append(allocator, .{
//                        .name = try allocator.dupe(u8, name),
//                        .value = .{ .content = try allocator.dupe(u8, "simulated_value"), .type = "xsd:string" },
//                    });
//                }
//                defer {
//                    for (params.items) |item| {
//                        allocator.free(item.name);
//                        allocator.free(item.value.content);
//                    }
//                    params.deinit(allocator);
//                }
//
//                const response = soap.SoapBody{
//                    .GetParameterValuesResponse = .{
//                        .parameter_list = .{ .parameters = params },
//                    },
//                };
//                const n = try lua.pushResult(thread, response);
//                status = try thread.resumeThread(n);
//            },
//            .SetParameterValues => |spv| {
//                var buf: [256]u8 = undefined;
//                const msg = try std.fmt.bufPrint(&buf, "[host] SetParameterValues: key={s} params=", .{spv.parameter_key});
//                try stdout.writeStreamingAll(init.io, msg);
//                for (spv.parameter_list.parameters.items) |p| {
//                    const part = try std.fmt.bufPrint(&buf, " {s}={s}", .{ p.name, p.value.content });
//                    try stdout.writeStreamingAll(init.io, part);
//                }
//                try stdout.writeStreamingAll(init.io, "\n");
//
//                const fault_body = soap.SoapBody{ .Fault = .{
//                    .faultcode = "soap:Client",
//                    .faultstring = "SetParameterValues failure",
//                    .detail = .{ .fault_code = 9007, .fault_string = "Invalid parameter" },
//                } };
//                const n = lua.pushError(thread, fault_body);
//                status = try thread.resumeThread(n);
//            },
//            .AddObject => |ao| {
//                var buf: [256]u8 = undefined;
//                const msg = try std.fmt.bufPrint(&buf, "[host] AddObject: {s} (key={s})\n", .{ ao.object_name, ao.parameter_key });
//                try stdout.writeStreamingAll(init.io, msg);
//
//                const fault_body = soap.SoapBody{ .Fault = .{
//                    .faultcode = "soap:Client",
//                    .faultstring = "AddObject not supported",
//                    .detail = .{ .fault_code = 9005, .fault_string = "Method not supported" },
//                } };
//                const n = lua.pushError(thread, fault_body);
//                status = try thread.resumeThread(n);
//            },
//            .DeleteObject => |dobj| {
//                var buf: [256]u8 = undefined;
//                const msg = try std.fmt.bufPrint(&buf, "[host] DeleteObject: {s} (key={s})\n", .{ dobj.object_name, dobj.parameter_key });
//                try stdout.writeStreamingAll(init.io, msg);
//
//                const response = soap.SoapBody{
//                    .DeleteObjectResponse = .{ .status = 0 },
//                };
//                const n = try lua.pushResult(thread, response);
//                status = try thread.resumeThread(n);
//            },
//            .ScheduleInform => |si| {
//                var buf: [256]u8 = undefined;
//                const msg = try std.fmt.bufPrint(&buf, "[host] ScheduleInform: key={s} delay={d}\n", .{ si.command_key, si.delay_seconds });
//                try stdout.writeStreamingAll(init.io, msg);
//
//                const response = soap.SoapBody{ .ScheduleInformResponse = .{} };
//                const n = try lua.pushResult(thread, response);
//                status = try thread.resumeThread(n);
//            },
//            .GetParameterNames => |gpn| {
//                var buf: [256]u8 = undefined;
//                const msg = try std.fmt.bufPrint(&buf, "[host] GetParameterNames: path={s} next_level={}\n", .{ gpn.parameter_path, gpn.next_level });
//                try stdout.writeStreamingAll(init.io, msg);
//
//                var params = std.ArrayList(cwmp.cwmpModel.ParameterInfoStruct).empty;
//                try params.append(allocator, .{ .name = try allocator.dupe(u8, "Device.A"), .writable = true });
//                try params.append(allocator, .{ .name = try allocator.dupe(u8, "Device.B"), .writable = false });
//                defer {
//                    for (params.items) |item| allocator.free(item.name);
//                    params.deinit(allocator);
//                }
//
//                const response = soap.SoapBody{
//                    .GetParameterNamesResponse = .{ .parameter_list = params },
//                };
//                const n = try lua.pushResult(thread, response);
//                status = try thread.resumeThread(n);
//            },
//            .GetParameterAttributes => |gpa| {
//                var buf: [256]u8 = undefined;
//                const msg = try std.fmt.bufPrint(&buf, "[host] GetParameterAttributes:", .{});
//                try stdout.writeStreamingAll(init.io, msg);
//                for (gpa.parameter_names.items) |name| {
//                    const part = try std.fmt.bufPrint(&buf, " {s}", .{name});
//                    try stdout.writeStreamingAll(init.io, part);
//                }
//                try stdout.writeStreamingAll(init.io, "\n");
//
//                var attrs = std.ArrayList(cwmp.cwmpModel.ParameterAttributeStruct).empty;
//                try attrs.append(allocator, .{
//                    .name = try allocator.dupe(u8, "Device.A"),
//                    .notification = 1,
//                    .access_list = .empty,
//                });
//                defer {
//                    for (attrs.items) |*item| item.deinit(allocator);
//                    attrs.deinit(allocator);
//                }
//
//                const response = soap.SoapBody{
//                    .GetParameterAttributesResponse = .{ .parameter_list = attrs },
//                };
//                const n = try lua.pushResult(thread, response);
//                status = try thread.resumeThread(n);
//            },
//            .SetParameterAttributes => |spa| {
//                var buf: [256]u8 = undefined;
//                const msg = try std.fmt.bufPrint(&buf, "[host] SetParameterAttributes: key={s}\n", .{spa.parameter_key});
//                try stdout.writeStreamingAll(init.io, msg);
//                for (spa.parameter_list.items) |p| {
//                    const part = try std.fmt.bufPrint(&buf, "  {s} notification={d} access_list=", .{ p.name, p.notification });
//                    try stdout.writeStreamingAll(init.io, part);
//                    for (p.access_list.items) |a| {
//                        const apart = try std.fmt.bufPrint(&buf, "{s} ", .{a});
//                        try stdout.writeStreamingAll(init.io, apart);
//                    }
//                    try stdout.writeStreamingAll(init.io, "\n");
//                }
//
//                const response = soap.SoapBody{
//                    .SetParameterAttributesResponse = .{ .status = 0 },
//                };
//                const n = try lua.pushResult(thread, response);
//                status = try thread.resumeThread(n);
//            },
//            .Download => |dl| {
//                var buf: [512]u8 = undefined;
//                const msg = try std.fmt.bufPrint(&buf, "[host] Download: key={s} type={s} url={s} size={d}\n", .{ dl.command_key, dl.file_type, dl.url, dl.file_size });
//                try stdout.writeStreamingAll(init.io, msg);
//
//                const response = soap.SoapBody{
//                    .DownloadResponse = .{
//                        .status = 0,
//                        .start_time = "2024-01-15T10:30:00",
//                        .complete_time = "2024-01-15T10:35:00",
//                    },
//                };
//                const n = try lua.pushResult(thread, response);
//                status = try thread.resumeThread(n);
//            },
//            else => {
//                try stdout.writeStreamingAll(init.io, "[host] unhandled SoapBody variant\n");
//                const n = lua.pushErrorMessage(thread, "unhandled rpc");
//                status = try thread.resumeThread(n);
//            },
//        }
//    }
//
//    var buf: [64]u8 = undefined;
//    const msg = try std.fmt.bufPrint(&buf, "[host] script finished with status: {}\n", .{status});
//    try stdout.writeStreamingAll(init.io, msg);
//}
