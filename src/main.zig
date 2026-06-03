const std = @import("std");
const Io = std.Io;
const xml = @import("xml");
const zlua = @import("zlua");

const zacs = @import("zacs");
const soap = @import("soap");
const cwmp = @import("cwmp");

const Lua = zlua.Lua;

pub fn main(_: std.process.Init) !void {}

test "deserialize header - ID only" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soapenv:Envelope
        \\  xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-0">
        \\  <soapenv:Header>
        \\    <cwmp:ID soapenv:mustUnderstand="1">1234567890</cwmp:ID>
        \\  </soapenv:Header>
        \\  <soapenv:Body/>
        \\</soapenv:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    try std.testing.expect(env.cwmp_version == .@"1_0");

    var found = false;
    for (env.headers.items) |h| {
        switch (h) {
            .Id => |id| {
                try std.testing.expectEqualStrings("1234567890", id.value);
                found = true;
            },
            else => {},
        }
    }
    try std.testing.expect(found);
}

test "deserialize header - HoldRequests" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soapenv:Envelope
        \\  xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-0">
        \\  <soapenv:Header>
        \\    <cwmp:HoldRequests soapenv:mustUnderstand="1">true</cwmp:HoldRequests>
        \\  </soapenv:Header>
        \\  <soapenv:Body/>
        \\</soapenv:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    try std.testing.expect(env.cwmp_version == .@"1_0");

    var found = false;
    for (env.headers.items) |h| {
        switch (h) {
            .HoldRequests => |hr| {
                try std.testing.expect(hr.value == true);
                found = true;
            },
            else => {},
        }
    }
    try std.testing.expect(found);
}

test "deserialize header - SessionTimeout" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soapenv:Envelope
        \\  xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soapenv:Header>
        \\    <cwmp:SessionTimeout soapenv:mustUnderstand="1">300</cwmp:SessionTimeout>
        \\  </soapenv:Header>
        \\  <soapenv:Body/>
        \\</soapenv:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    try std.testing.expect(env.cwmp_version == .@"1_2");

    var found = false;
    for (env.headers.items) |h| {
        switch (h) {
            .SessionTimeout => |st| {
                try std.testing.expectEqual(@as(u32, 300), st.value);
                found = true;
            },
            else => {},
        }
    }
    try std.testing.expect(found);
}

test "deserialize header - SupportedCwmpVersions" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soapenv:Envelope
        \\  xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soapenv:Header>
        \\    <cwmp:SupportedCWMPVersions soapenv:mustUnderstand="1">1-0,1-2,1-4</cwmp:SupportedCWMPVersions>
        \\  </soapenv:Header>
        \\  <soapenv:Body/>
        \\</soapenv:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    try std.testing.expect(env.cwmp_version == .@"1_2");

    var found = false;
    for (env.headers.items) |h| {
        switch (h) {
            .SupportedCwmpVersions => |scv| {
                try std.testing.expectEqualStrings("1-0,1-2,1-4", scv.value);
                found = true;
            },
            else => {},
        }
    }
    try std.testing.expect(found);
}

test "deserialize header - UseCwmpVersion" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soapenv:Envelope
        \\  xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soapenv:Header>
        \\    <cwmp:UseCWMPVersion soapenv:mustUnderstand="1">1-4</cwmp:UseCWMPVersion>
        \\  </soapenv:Header>
        \\  <soapenv:Body/>
        \\</soapenv:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    try std.testing.expect(env.cwmp_version == .@"1_2");

    var found = false;
    for (env.headers.items) |h| {
        switch (h) {
            .UseCwmpVersion => |ucv| {
                try std.testing.expectEqualStrings("1-4", ucv.value);
                try std.testing.expect(ucv.must_understand);
                found = true;
            },
            else => {},
        }
    }
    try std.testing.expect(found);
}

test "deserialize header - Id and SessionTimeout" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soapenv:Envelope
        \\  xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soapenv:Header>
        \\    <cwmp:ID soapenv:mustUnderstand="1">123453</cwmp:ID>
        \\    <cwmp:SessionTimeout soapenv:mustUnderstand="1">1500</cwmp:SessionTimeout>
        \\  </soapenv:Header>
        \\  <soapenv:Body/>
        \\</soapenv:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    try std.testing.expect(env.cwmp_version == .@"1_2");

    var found_id = false;
    var found_session_timeout = false;
    for (env.headers.items) |h| {
        switch (h) {
            .Id => |id| {
                try std.testing.expectEqualStrings("123453", id.value);
                found_id = true;
            },
            .SessionTimeout => |st| {
                try std.testing.expectEqual(1500, st.value);
                try std.testing.expect(st.must_understand.?);
                found_session_timeout = true;
            },
            else => {},
        }
    }
    try std.testing.expect(found_id);
    try std.testing.expect(found_session_timeout);
}

test "deserialize body - GetRPCMethodsResponse" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:soapenc="http://schemas.xmlsoap.org/soap/encoding/"
        \\  xmlns:xsd="http://www.w3.org/2001/XMLSchema"
        \\  xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:GetRPCMethodsResponse>
        \\      <MethodList soapenc:arrayType="xsd:string[3]">
        \\        <string>GetRPCMethods</string>
        \\        <string>SetParameterValues</string>
        \\        <string>GetParameterNames</string>
        \\      </MethodList>
        \\    </cwmp:GetRPCMethodsResponse>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();
    try std.testing.expect(env.cwmp_version == .@"1_2");

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .GetRPCMethodsResponse => |rpc| {
            const expected = [_][]const u8{
                "GetRPCMethods",
                "SetParameterValues",
                "GetParameterNames",
            };
            try std.testing.expectEqual(expected.len, rpc.method_list.items.len);
            for (expected, rpc.method_list.items) |exp, got| {
                try std.testing.expectEqualStrings(exp, got);
            }
        },
        else => return error.UnexpectedBody,
    }
}

test "deserialize body - SetParameterValuesResponse" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:SetParameterValuesResponse>
        \\      <Status>0</Status>
        \\    </cwmp:SetParameterValuesResponse>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();
    try std.testing.expect(env.cwmp_version == .@"1_2");

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .SetParameterValuesResponse => |rpc| {
            try std.testing.expectEqual(@as(u32, 0), rpc.status);
        },
        else => return error.UnexpectedBody,
    }
}

test "deserialize body - SetParameterValuesResponse status 1" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-0">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:SetParameterValuesResponse>
        \\      <Status>1</Status>
        \\    </cwmp:SetParameterValuesResponse>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();
    try std.testing.expect(env.cwmp_version == .@"1_0");

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .SetParameterValuesResponse => |rpc| {
            try std.testing.expectEqual(@as(u32, 1), rpc.status);
        },
        else => return error.UnexpectedBody,
    }
}

test "serialize SetParameterValues" {
    const cwmpModel = cwmp.cwmpModel;
    const cwmpRPC = cwmp.cwmpRPC;

    var parameters = std.ArrayList(cwmpModel.ParameterValueStruct).empty;
    try parameters.append(std.testing.allocator, .{
        .name = try std.testing.allocator.dupe(u8, "InternetGatewayDevice.ManagementServer.URL"),
        .value = .{ .content = try std.testing.allocator.dupe(u8, "http://acs.example.com"), .type = try std.testing.allocator.dupe(u8, "xsd:string") },
    });
    try parameters.append(std.testing.allocator, .{
        .name = try std.testing.allocator.dupe(u8, "InternetGatewayDevice.ManagementServer.PeriodicInformInterval"),
        .value = .{ .content = try std.testing.allocator.dupe(u8, "300"), .type = try std.testing.allocator.dupe(u8, "xsd:unsignedInt") },
    });

    var spv = cwmpRPC.SetParameterValues{
        .parameter_list = .{ .parameters = parameters },
        .parameter_key = "test-key-123",
    };
    defer {
        spv.parameter_list.deinit(std.testing.allocator);
    }

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try cwmpRPC.encodeSetParameterValues(&xml_writer, spv);

    const output = bytes.written();
    const expected =
        \\<SetParameterValues>
        \\  <ParameterList soapenc:arrayType="cwmp:ParameterValueStruct[2]">
        \\    <ParameterValueStruct>
        \\      <Name>InternetGatewayDevice.ManagementServer.URL</Name>
        \\      <Value xsi:type="xsd:string">http://acs.example.com</Value>
        \\    </ParameterValueStruct>
        \\    <ParameterValueStruct>
        \\      <Name>InternetGatewayDevice.ManagementServer.PeriodicInformInterval</Name>
        \\      <Value xsi:type="xsd:unsignedInt">300</Value>
        \\    </ParameterValueStruct>
        \\  </ParameterList>
        \\  <ParameterKey>test-key-123</ParameterKey>
        \\</SetParameterValues>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "serialize AddObject" {
    const cwmpRPC = cwmp.cwmpRPC;

    const ao = cwmpRPC.AddObject{
        .object_name = "InternetGatewayDevice.WANDevice.1.WANConnectionDevice.1.WANIPConnection.1.",
        .parameter_key = "add-key-456",
    };

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try cwmpRPC.encodeAddObject(&xml_writer, ao);

    const output = bytes.written();
    const expected =
        \\<AddObject>
        \\  <ObjectName>InternetGatewayDevice.WANDevice.1.WANConnectionDevice.1.WANIPConnection.1.</ObjectName>
        \\  <ParameterKey>add-key-456</ParameterKey>
        \\</AddObject>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "serialize DeleteObject" {
    const cwmpRPC = cwmp.cwmpRPC;

    const dobj = cwmpRPC.DeleteObject{
        .object_name = "InternetGatewayDevice.WANDevice.1.WANConnectionDevice.1.WANIPConnection.1.",
        .parameter_key = "del-key-789",
    };

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try cwmpRPC.encodeDeleteObject(&xml_writer, dobj);

    const output = bytes.written();
    const expected =
        \\<DeleteObject>
        \\  <ObjectName>InternetGatewayDevice.WANDevice.1.WANConnectionDevice.1.WANIPConnection.1.</ObjectName>
        \\  <ParameterKey>del-key-789</ParameterKey>
        \\</DeleteObject>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "deserialize body - AddObjectResponse" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:AddObjectResponse>
        \\      <InstanceNumber>5</InstanceNumber>
        \\      <Status>0</Status>
        \\    </cwmp:AddObjectResponse>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .AddObjectResponse => |rpc| {
            try std.testing.expectEqual(@as(u32, 5), rpc.instance_number);
            try std.testing.expectEqual(@as(u32, 0), rpc.status);
        },
        else => return error.UnexpectedBody,
    }
}

test "deserialize body - DeleteObjectResponse" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:DeleteObjectResponse>
        \\      <Status>0</Status>
        \\    </cwmp:DeleteObjectResponse>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .DeleteObjectResponse => |rpc| {
            try std.testing.expectEqual(@as(u32, 0), rpc.status);
        },
        else => return error.UnexpectedBody,
    }
}

test "serialize Envelope with ID header and AddObject body" {
    var env = soap.Envelope.init(std.testing.allocator);
    env.cwmp_version = .@"1_2";

    try env.headers.append(std.testing.allocator, .{ .Id = .{ .must_understand = true, .value = try std.testing.allocator.dupe(u8, "12345") } });

    env.body = .{ .AddObject = .{ .object_name = try std.testing.allocator.dupe(u8, "InternetGatewayDevice.LANDevice.1."), .parameter_key = try std.testing.allocator.dupe(u8, "my-key") } };
    defer env.deinit();

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try soap.serializeSoapEnvelope(&xml_writer, env);

    const output = bytes.written();
    const expected =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:soapenc="http://schemas.xmlsoap.org/soap/encoding/" xmlns:cwmp="urn:dslforum-org:cwmp-1-2" xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
        \\  <soapenv:Header>
        \\    <cwmp:ID soapenv:mustUnderstand="1">12345</cwmp:ID>
        \\  </soapenv:Header>
        \\  <soapenv:Body>
        \\    <AddObject>
        \\      <ObjectName>InternetGatewayDevice.LANDevice.1.</ObjectName>
        \\      <ParameterKey>my-key</ParameterKey>
        \\    </AddObject>
        \\  </soapenv:Body>
        \\</soapenv:Envelope>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "serialize Envelope with multiple headers and SetParameterValues body" {
    const cwmpModel = cwmp.cwmpModel;

    var env = soap.Envelope.init(std.testing.allocator);
    env.cwmp_version = .@"1_0";

    try env.headers.append(std.testing.allocator, .{ .Id = .{ .must_understand = true, .value = try std.testing.allocator.dupe(u8, "999") } });
    try env.headers.append(std.testing.allocator, .{ .HoldRequests = .{ .must_understand = false, .value = true } });

    var parameters = std.ArrayList(cwmpModel.ParameterValueStruct).empty;
    try parameters.append(std.testing.allocator, .{
        .name = try std.testing.allocator.dupe(u8, "Device.ManagementServer.URL"),
        .value = .{ .content = try std.testing.allocator.dupe(u8, "http://example.com"), .type = try std.testing.allocator.dupe(u8, "xsd:string") },
    });

    env.body = .{ .SetParameterValues = .{
        .parameter_list = .{ .parameters = parameters },
        .parameter_key = try std.testing.allocator.dupe(u8, "spv-key"),
    } };
    defer env.deinit();

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try soap.serializeSoapEnvelope(&xml_writer, env);

    const output = bytes.written();
    const expected =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:soapenc="http://schemas.xmlsoap.org/soap/encoding/" xmlns:cwmp="urn:dslforum-org:cwmp-1-0" xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
        \\  <soapenv:Header>
        \\    <cwmp:ID soapenv:mustUnderstand="1">999</cwmp:ID>
        \\    <cwmp:HoldRequests soapenv:mustUnderstand="0">1</cwmp:HoldRequests>
        \\  </soapenv:Header>
        \\  <soapenv:Body>
        \\    <SetParameterValues>
        \\      <ParameterList soapenc:arrayType="cwmp:ParameterValueStruct[1]">
        \\        <ParameterValueStruct>
        \\          <Name>Device.ManagementServer.URL</Name>
        \\          <Value xsi:type="xsd:string">http://example.com</Value>
        \\        </ParameterValueStruct>
        \\      </ParameterList>
        \\      <ParameterKey>spv-key</ParameterKey>
        \\    </SetParameterValues>
        \\  </soapenv:Body>
        \\</soapenv:Envelope>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "deserialize body - Inform" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:soapenc="http://schemas.xmlsoap.org/soap/encoding/"
        \\  xmlns:xsd="http://www.w3.org/2001/XMLSchema"
        \\  xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header>
        \\    <cwmp:ID soap:mustUnderstand="1">SESSION-123</cwmp:ID>
        \\  </soap:Header>
        \\  <soap:Body>
        \\    <cwmp:Inform>
        \\      <DeviceId>
        \\        <Manufacturer>ACME</Manufacturer>
        \\        <OUI>001122</OUI>
        \\        <ProductClass>Router</ProductClass>
        \\        <SerialNumber>ABC123456</SerialNumber>
        \\      </DeviceId>
        \\      <Event soapenc:arrayType="cwmp:EventStruct[2]">
        \\        <EventStruct>
        \\          <EventCode>2 PERIODIC</EventCode>
        \\          <CommandKey></CommandKey>
        \\        </EventStruct>
        \\        <EventStruct>
        \\          <EventCode>4 VALUE CHANGE</EventCode>
        \\          <CommandKey>cmd-key-1</CommandKey>
        \\        </EventStruct>
        \\      </Event>
        \\      <MaxEnvelopes>1</MaxEnvelopes>
        \\      <CurrentTime>2024-01-15T10:30:00</CurrentTime>
        \\      <RetryCount>3</RetryCount>
        \\      <ParameterList soapenc:arrayType="cwmp:ParameterValueStruct[2]">
        \\        <ParameterValueStruct>
        \\          <Name>InternetGatewayDevice.DeviceInfo.HardwareVersion</Name>
        \\          <Value xsi:type="xsd:string">1.0</Value>
        \\        </ParameterValueStruct>
        \\        <ParameterValueStruct>
        \\          <Name>InternetGatewayDevice.DeviceInfo.SoftwareVersion</Name>
        \\          <Value xsi:type="xsd:string">2.0.1</Value>
        \\        </ParameterValueStruct>
        \\      </ParameterList>
        \\    </cwmp:Inform>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    try std.testing.expect(env.cwmp_version == .@"1_2");

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .Inform => |rpc| {
            try std.testing.expectEqualStrings("ACME", rpc.device_id.manufacturer);
            try std.testing.expectEqualStrings("001122", rpc.device_id.oui);
            try std.testing.expectEqualStrings("Router", rpc.device_id.product_class);
            try std.testing.expectEqualStrings("ABC123456", rpc.device_id.serial_number);

            try std.testing.expectEqual(@as(usize, 2), rpc.event_list.events.items.len);
            try std.testing.expectEqualStrings("2 PERIODIC", rpc.event_list.events.items[0].event_code);
            try std.testing.expectEqualStrings("", rpc.event_list.events.items[0].command_key);
            try std.testing.expectEqualStrings("4 VALUE CHANGE", rpc.event_list.events.items[1].event_code);
            try std.testing.expectEqualStrings("cmd-key-1", rpc.event_list.events.items[1].command_key);

            try std.testing.expectEqual(@as(u32, 1), rpc.max_envelopes);
            try std.testing.expectEqualStrings("2024-01-15T10:30:00", rpc.current_time);
            try std.testing.expectEqual(@as(u32, 3), rpc.retry_count);

            try std.testing.expectEqual(@as(usize, 2), rpc.parameter_list.parameters.items.len);
            try std.testing.expectEqualStrings("InternetGatewayDevice.DeviceInfo.HardwareVersion", rpc.parameter_list.parameters.items[0].name);
            try std.testing.expectEqualStrings("1.0", rpc.parameter_list.parameters.items[0].value.content);
            try std.testing.expectEqualStrings("InternetGatewayDevice.DeviceInfo.SoftwareVersion", rpc.parameter_list.parameters.items[1].name);
            try std.testing.expectEqualStrings("2.0.1", rpc.parameter_list.parameters.items[1].value.content);
        },
        else => return error.UnexpectedBody,
    }
}

test "deserialize body - Inform cwmp 1.0" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:soapenc="http://schemas.xmlsoap.org/soap/encoding/"
        \\  xmlns:xsd="http://www.w3.org/2001/XMLSchema"
        \\  xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-0">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:Inform>
        \\      <DeviceId>
        \\        <Manufacturer>TestMfg</Manufacturer>
        \\        <OUI>AABBCC</OUI>
        \\        <ProductClass>Modem</ProductClass>
        \\        <SerialNumber>SN0001</SerialNumber>
        \\      </DeviceId>
        \\      <Event soapenc:arrayType="cwmp:EventStruct[1]">
        \\        <EventStruct>
        \\          <EventCode>1 BOOT</EventCode>
        \\          <CommandKey></CommandKey>
        \\        </EventStruct>
        \\      </Event>
        \\      <MaxEnvelopes>1</MaxEnvelopes>
        \\      <CurrentTime>2025-06-01T00:00:00</CurrentTime>
        \\      <RetryCount>0</RetryCount>
        \\      <ParameterList soapenc:arrayType="cwmp:ParameterValueStruct[1]">
        \\        <ParameterValueStruct>
        \\          <Name>Device.DeviceInfo.Manufacturer</Name>
        \\          <Value xsi:type="xsd:string">TestMfg</Value>
        \\        </ParameterValueStruct>
        \\      </ParameterList>
        \\    </cwmp:Inform>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    try std.testing.expect(env.cwmp_version == .@"1_0");

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .Inform => |rpc| {
            try std.testing.expectEqualStrings("TestMfg", rpc.device_id.manufacturer);
            try std.testing.expectEqualStrings("AABBCC", rpc.device_id.oui);
            try std.testing.expectEqual(@as(usize, 1), rpc.event_list.events.items.len);
            try std.testing.expectEqualStrings("1 BOOT", rpc.event_list.events.items[0].event_code);
            try std.testing.expectEqual(@as(u32, 0), rpc.retry_count);
        },
        else => return error.UnexpectedBody,
    }
}

test "deserialize body - InformResponse" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:InformResponse>
        \\      <MaxEnvelopes>1</MaxEnvelopes>
        \\    </cwmp:InformResponse>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .InformResponse => |rpc| {
            try std.testing.expectEqual(@as(u32, 1), rpc.max_envelopes);
        },
        else => return error.UnexpectedBody,
    }
}

test "serialize InformResponse" {
    var env = soap.Envelope.init(std.testing.allocator);
    env.cwmp_version = .@"1_2";

    try env.headers.append(std.testing.allocator, .{ .Id = .{ .must_understand = true, .value = try std.testing.allocator.dupe(u8, "SESSION-123") } });

    env.body = .{ .InformResponse = .{ .max_envelopes = 1 } };
    defer env.deinit();

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try soap.serializeSoapEnvelope(&xml_writer, env);

    const output = bytes.written();
    const expected =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:soapenc="http://schemas.xmlsoap.org/soap/encoding/" xmlns:cwmp="urn:dslforum-org:cwmp-1-2" xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
        \\  <soapenv:Header>
        \\    <cwmp:ID soapenv:mustUnderstand="1">SESSION-123</cwmp:ID>
        \\  </soapenv:Header>
        \\  <soapenv:Body>
        \\    <InformResponse>
        \\      <MaxEnvelopes>1</MaxEnvelopes>
        \\    </InformResponse>
        \\  </soapenv:Body>
        \\</soapenv:Envelope>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "serialize InformResponse cwmp 1.0" {
    var env = soap.Envelope.init(std.testing.allocator);
    env.cwmp_version = .@"1_0";

    env.body = .{ .InformResponse = .{ .max_envelopes = 5 } };
    defer env.deinit();

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try soap.serializeSoapEnvelope(&xml_writer, env);

    const output = bytes.written();
    const expected =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:soapenc="http://schemas.xmlsoap.org/soap/encoding/" xmlns:cwmp="urn:dslforum-org:cwmp-1-0" xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
        \\  <soapenv:Header>
        \\  </soapenv:Header>
        \\  <soapenv:Body>
        \\    <InformResponse>
        \\      <MaxEnvelopes>5</MaxEnvelopes>
        \\    </InformResponse>
        \\  </soapenv:Body>
        \\</soapenv:Envelope>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "deserialize body - SOAP Fault with CWMP detail" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header>
        \\    <cwmp:ID soap:mustUnderstand="1">FAULT-001</cwmp:ID>
        \\  </soap:Header>
        \\  <soap:Body>
        \\    <soap:Fault>
        \\      <faultcode>soap:Client</faultcode>
        \\      <faultstring>CWMP fault</faultstring>
        \\      <detail>
        \\        <cwmp:Fault>
        \\          <FaultCode>9001</FaultCode>
        \\          <FaultString>Request denied</FaultString>
        \\        </cwmp:Fault>
        \\      </detail>
        \\    </soap:Fault>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    try std.testing.expect(env.cwmp_version == .@"1_2");

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .Fault => |fault| {
            try std.testing.expectEqualStrings("soap:Client", fault.faultcode);
            try std.testing.expectEqualStrings("CWMP fault", fault.faultstring);

            const detail = fault.detail orelse return error.MissingDetail;
            try std.testing.expectEqual(@as(u32, 9001), detail.fault_code);
            try std.testing.expectEqualStrings("Request denied", detail.fault_string);
        },
        else => return error.UnexpectedBody,
    }
}

test "deserialize body - SOAP Fault without CWMP detail" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-0">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <soap:Fault>
        \\      <faultcode>soap:Server</faultcode>
        \\      <faultstring>Internal Server Error</faultstring>
        \\    </soap:Fault>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .Fault => |fault| {
            try std.testing.expectEqualStrings("soap:Server", fault.faultcode);
            try std.testing.expectEqualStrings("Internal Server Error", fault.faultstring);
            try std.testing.expect(fault.detail == null);
        },
        else => return error.UnexpectedBody,
    }
}

test "serialize SOAP Fault with CWMP detail" {
    var env = soap.Envelope.init(std.testing.allocator);
    env.cwmp_version = .@"1_2";

    try env.headers.append(std.testing.allocator, .{ .Id = .{ .must_understand = true, .value = try std.testing.allocator.dupe(u8, "FAULT-001") } });

    env.body = .{ .Fault = .{
        .faultcode = try std.testing.allocator.dupe(u8, "soap:Client"),
        .faultstring = try std.testing.allocator.dupe(u8, "CWMP fault"),
        .detail = .{
            .fault_code = 9001,
            .fault_string = try std.testing.allocator.dupe(u8, "Request denied"),
        },
    } };
    defer env.deinit();

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try soap.serializeSoapEnvelope(&xml_writer, env);

    const output = bytes.written();
    const expected =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:soapenc="http://schemas.xmlsoap.org/soap/encoding/" xmlns:cwmp="urn:dslforum-org:cwmp-1-2" xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
        \\  <soapenv:Header>
        \\    <cwmp:ID soapenv:mustUnderstand="1">FAULT-001</cwmp:ID>
        \\  </soapenv:Header>
        \\  <soapenv:Body>
        \\    <soapenv:Fault>
        \\      <faultcode>soap:Client</faultcode>
        \\      <faultstring>CWMP fault</faultstring>
        \\      <detail>
        \\        <cwmp:Fault>
        \\          <FaultCode>9001</FaultCode>
        \\          <FaultString>Request denied</FaultString>
        \\        </cwmp:Fault>
        \\      </detail>
        \\    </soapenv:Fault>
        \\  </soapenv:Body>
        \\</soapenv:Envelope>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "serialize SOAP Fault without CWMP detail" {
    var env = soap.Envelope.init(std.testing.allocator);
    env.cwmp_version = .@"1_0";

    env.body = .{ .Fault = .{
        .faultcode = try std.testing.allocator.dupe(u8, "soap:Server"),
        .faultstring = try std.testing.allocator.dupe(u8, "Internal Server Error"),
        .detail = null,
    } };
    defer env.deinit();

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try soap.serializeSoapEnvelope(&xml_writer, env);

    const output = bytes.written();
    const expected =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:soapenc="http://schemas.xmlsoap.org/soap/encoding/" xmlns:cwmp="urn:dslforum-org:cwmp-1-0" xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
        \\  <soapenv:Header>
        \\  </soapenv:Header>
        \\  <soapenv:Body>
        \\    <soapenv:Fault>
        \\      <faultcode>soap:Server</faultcode>
        \\      <faultstring>Internal Server Error</faultstring>
        \\    </soapenv:Fault>
        \\  </soapenv:Body>
        \\</soapenv:Envelope>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "serialize ScheduleInform" {
    const cwmpRPC = cwmp.cwmpRPC;

    const si = cwmpRPC.ScheduleInform{
        .command_key = "sched-key-001",
        .delay_seconds = 30,
    };

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try cwmpRPC.encodeScheduleInform(&xml_writer, si);

    const output = bytes.written();
    const expected =
        \\<ScheduleInform>
        \\  <CommandKey>sched-key-001</CommandKey>
        \\  <DelaySeconds>30</DelaySeconds>
        \\</ScheduleInform>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "deserialize body - ScheduleInform" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:ScheduleInform>
        \\      <CommandKey>my-cmd-key</CommandKey>
        \\      <DelaySeconds>60</DelaySeconds>
        \\    </cwmp:ScheduleInform>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .ScheduleInform => |rpc| {
            try std.testing.expectEqualStrings("my-cmd-key", rpc.command_key);
            try std.testing.expectEqual(@as(u32, 60), rpc.delay_seconds);
        },
        else => return error.UnexpectedBody,
    }
}

test "deserialize body - ScheduleInformResponse" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:ScheduleInformResponse>
        \\    </cwmp:ScheduleInformResponse>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .ScheduleInformResponse => {},
        else => return error.UnexpectedBody,
    }
}

test "serialize SetParameterAttributes" {
    const cwmpModel = cwmp.cwmpModel;
    const cwmpRPC = cwmp.cwmpRPC;

    var access_list_1 = std.ArrayList([]const u8).empty;
    try access_list_1.append(std.testing.allocator, try std.testing.allocator.dupe(u8, "Subscriber"));

    var access_list_2 = std.ArrayList([]const u8).empty;
    try access_list_2.append(std.testing.allocator, try std.testing.allocator.dupe(u8, "Admin"));
    try access_list_2.append(std.testing.allocator, try std.testing.allocator.dupe(u8, "Subscriber"));

    var parameter_list = std.ArrayList(cwmpModel.SetParameterAttributesStruct).empty;
    try parameter_list.append(std.testing.allocator, .{
        .name = try std.testing.allocator.dupe(u8, "InternetGatewayDevice.ManagementServer.URL"),
        .notification_change = true,
        .notification = 1,
        .access_list_change = true,
        .access_list = access_list_1,
    });
    try parameter_list.append(std.testing.allocator, .{
        .name = try std.testing.allocator.dupe(u8, "InternetGatewayDevice.ManagementServer.PeriodicInformInterval"),
        .notification_change = false,
        .notification = 0,
        .access_list_change = true,
        .access_list = access_list_2,
    });

    var spa = cwmpRPC.SetParameterAttributes{
        .parameter_list = parameter_list,
        .parameter_key = "spa-key-123",
    };
    defer {
        for (spa.parameter_list.items) |*item| {
            item.deinit(std.testing.allocator);
        }
        spa.parameter_list.deinit(std.testing.allocator);
    }

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try cwmpRPC.encodeSetParameterAttributes(&xml_writer, spa);

    const output = bytes.written();
    const expected =
        \\<SetParameterAttributes>
        \\  <ParameterList soapenc:arrayType="cwmp:SetParameterAttributesStruct[2]">
        \\    <SetParameterAttributesStruct>
        \\      <Name>InternetGatewayDevice.ManagementServer.URL</Name>
        \\      <NotificationChange>1</NotificationChange>
        \\      <Notification>1</Notification>
        \\      <AccessListChange>1</AccessListChange>
        \\      <AccessList soapenc:arrayType="xsd:string[1]">
        \\        <string>Subscriber</string>
        \\      </AccessList>
        \\    </SetParameterAttributesStruct>
        \\    <SetParameterAttributesStruct>
        \\      <Name>InternetGatewayDevice.ManagementServer.PeriodicInformInterval</Name>
        \\      <NotificationChange>0</NotificationChange>
        \\      <Notification>0</Notification>
        \\      <AccessListChange>1</AccessListChange>
        \\      <AccessList soapenc:arrayType="xsd:string[2]">
        \\        <string>Admin</string>
        \\        <string>Subscriber</string>
        \\      </AccessList>
        \\    </SetParameterAttributesStruct>
        \\  </ParameterList>
        \\  <ParameterKey>spa-key-123</ParameterKey>
        \\</SetParameterAttributes>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "deserialize body - SetParameterAttributes" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:soapenc="http://schemas.xmlsoap.org/soap/encoding/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:SetParameterAttributes>
        \\      <ParameterList soapenc:arrayType="cwmp:SetParameterAttributesStruct[1]">
        \\        <SetParameterAttributesStruct>
        \\          <Name>Device.ManagementServer.URL</Name>
        \\          <NotificationChange>1</NotificationChange>
        \\          <Notification>2</Notification>
        \\          <AccessListChange>1</AccessListChange>
        \\          <AccessList soapenc:arrayType="xsd:string[1]">
        \\            <string>Admin</string>
        \\          </AccessList>
        \\        </SetParameterAttributesStruct>
        \\      </ParameterList>
        \\      <ParameterKey>spa-test-key</ParameterKey>
        \\    </cwmp:SetParameterAttributes>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .SetParameterAttributes => |rpc| {
            try std.testing.expectEqual(@as(usize, 1), rpc.parameter_list.items.len);
            try std.testing.expectEqualStrings("Device.ManagementServer.URL", rpc.parameter_list.items[0].name);
            try std.testing.expect(rpc.parameter_list.items[0].notification_change);
            try std.testing.expectEqual(@as(u32, 2), rpc.parameter_list.items[0].notification);
            try std.testing.expect(rpc.parameter_list.items[0].access_list_change);
            try std.testing.expectEqual(@as(usize, 1), rpc.parameter_list.items[0].access_list.items.len);
            try std.testing.expectEqualStrings("Admin", rpc.parameter_list.items[0].access_list.items[0]);
            try std.testing.expectEqualStrings("spa-test-key", rpc.parameter_key);
        },
        else => return error.UnexpectedBody,
    }
}

test "deserialize body - SetParameterAttributesResponse" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:SetParameterAttributesResponse>
        \\      <Status>0</Status>
        \\    </cwmp:SetParameterAttributesResponse>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .SetParameterAttributesResponse => |rpc| {
            try std.testing.expectEqual(@as(u32, 0), rpc.status);
        },
        else => return error.UnexpectedBody,
    }
}

test "serialize GetParameterNames" {
    const cwmpRPC = cwmp.cwmpRPC;

    const gpn = cwmpRPC.GetParameterNames{
        .parameter_path = "InternetGatewayDevice.ManagementServer.",
        .next_level = false,
    };

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try cwmpRPC.encodeGetParameterNames(&xml_writer, gpn);

    const output = bytes.written();
    const expected =
        \\<GetParameterNames>
        \\  <ParameterPath>InternetGatewayDevice.ManagementServer.</ParameterPath>
        \\  <NextLevel>0</NextLevel>
        \\</GetParameterNames>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "deserialize body - GetParameterNames" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:GetParameterNames>
        \\      <ParameterPath>Device.ManagementServer.</ParameterPath>
        \\      <NextLevel>1</NextLevel>
        \\    </cwmp:GetParameterNames>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .GetParameterNames => |rpc| {
            try std.testing.expectEqualStrings("Device.ManagementServer.", rpc.parameter_path);
            try std.testing.expect(rpc.next_level);
        },
        else => return error.UnexpectedBody,
    }
}

test "deserialize body - GetParameterNamesResponse" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:soapenc="http://schemas.xmlsoap.org/soap/encoding/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:GetParameterNamesResponse>
        \\      <ParameterList soapenc:arrayType="cwmp:ParameterInfoStruct[2]">
        \\        <ParameterInfoStruct>
        \\          <Name>InternetGatewayDevice.ManagementServer.URL</Name>
        \\          <Writable>1</Writable>
        \\        </ParameterInfoStruct>
        \\        <ParameterInfoStruct>
        \\          <Name>InternetGatewayDevice.ManagementServer.PeriodicInformInterval</Name>
        \\          <Writable>0</Writable>
        \\        </ParameterInfoStruct>
        \\      </ParameterList>
        \\    </cwmp:GetParameterNamesResponse>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .GetParameterNamesResponse => |rpc| {
            try std.testing.expectEqual(@as(usize, 2), rpc.parameter_list.items.len);
            try std.testing.expectEqualStrings("InternetGatewayDevice.ManagementServer.URL", rpc.parameter_list.items[0].name);
            try std.testing.expect(rpc.parameter_list.items[0].writable);
            try std.testing.expectEqualStrings("InternetGatewayDevice.ManagementServer.PeriodicInformInterval", rpc.parameter_list.items[1].name);
            try std.testing.expect(!rpc.parameter_list.items[1].writable);
        },
        else => return error.UnexpectedBody,
    }
}

test "serialize GetParameterNamesResponse" {
    const cwmpModel = cwmp.cwmpModel;
    const cwmpRPC = cwmp.cwmpRPC;

    var parameter_list = std.ArrayList(cwmpModel.ParameterInfoStruct).empty;
    try parameter_list.append(std.testing.allocator, .{
        .name = try std.testing.allocator.dupe(u8, "Device.ManagementServer.URL"),
        .writable = true,
    });
    try parameter_list.append(std.testing.allocator, .{
        .name = try std.testing.allocator.dupe(u8, "Device.ManagementServer.Username"),
        .writable = false,
    });

    var gpn_resp = cwmpRPC.GetParameterNamesResponse{
        .parameter_list = parameter_list,
    };
    defer {
        for (gpn_resp.parameter_list.items) |*item| item.deinit(std.testing.allocator);
        gpn_resp.parameter_list.deinit(std.testing.allocator);
    }

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try cwmpRPC.encodeGetParameterNamesResponse(&xml_writer, gpn_resp);

    const output = bytes.written();
    const expected =
        \\<GetParameterNamesResponse>
        \\  <ParameterList soapenc:arrayType="cwmp:ParameterInfoStruct[2]">
        \\    <ParameterInfoStruct>
        \\      <Name>Device.ManagementServer.URL</Name>
        \\      <Writable>1</Writable>
        \\    </ParameterInfoStruct>
        \\    <ParameterInfoStruct>
        \\      <Name>Device.ManagementServer.Username</Name>
        \\      <Writable>0</Writable>
        \\    </ParameterInfoStruct>
        \\  </ParameterList>
        \\</GetParameterNamesResponse>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "serialize GetParameterAttributes" {
    const cwmpRPC = cwmp.cwmpRPC;

    var parameter_names = std.ArrayList([]const u8).empty;
    try parameter_names.append(std.testing.allocator, try std.testing.allocator.dupe(u8, "InternetGatewayDevice.ManagementServer.URL"));
    try parameter_names.append(std.testing.allocator, try std.testing.allocator.dupe(u8, "InternetGatewayDevice.ManagementServer.Username"));

    var gpa = cwmpRPC.GetParameterAttributes{
        .parameter_names = parameter_names,
    };
    defer {
        for (gpa.parameter_names.items) |item| std.testing.allocator.free(item);
        gpa.parameter_names.deinit(std.testing.allocator);
    }

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try cwmpRPC.encodeGetParameterAttributes(&xml_writer, gpa);

    const output = bytes.written();
    const expected =
        \\<GetParameterAttributes>
        \\  <ParameterNames soapenc:arrayType="xsd:string[2]">
        \\    <string>InternetGatewayDevice.ManagementServer.URL</string>
        \\    <string>InternetGatewayDevice.ManagementServer.Username</string>
        \\  </ParameterNames>
        \\</GetParameterAttributes>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "deserialize body - GetParameterAttributes" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:soapenc="http://schemas.xmlsoap.org/soap/encoding/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:GetParameterAttributes>
        \\      <ParameterNames soapenc:arrayType="xsd:string[2]">
        \\        <string>Device.ManagementServer.URL</string>
        \\        <string>Device.ManagementServer.Username</string>
        \\      </ParameterNames>
        \\    </cwmp:GetParameterAttributes>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .GetParameterAttributes => |rpc| {
            try std.testing.expectEqual(@as(usize, 2), rpc.parameter_names.items.len);
            try std.testing.expectEqualStrings("Device.ManagementServer.URL", rpc.parameter_names.items[0]);
            try std.testing.expectEqualStrings("Device.ManagementServer.Username", rpc.parameter_names.items[1]);
        },
        else => return error.UnexpectedBody,
    }
}

test "deserialize body - GetParameterAttributesResponse" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:soapenc="http://schemas.xmlsoap.org/soap/encoding/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:GetParameterAttributesResponse>
        \\      <ParameterList soapenc:arrayType="cwmp:ParameterAttributeStruct[2]">
        \\        <ParameterAttributeStruct>
        \\          <Name>InternetGatewayDevice.ManagementServer.URL</Name>
        \\          <Notification>0</Notification>
        \\          <AccessList soapenc:arrayType="xsd:string[1]">
        \\            <string>Subscriber</string>
        \\          </AccessList>
        \\        </ParameterAttributeStruct>
        \\        <ParameterAttributeStruct>
        \\          <Name>InternetGatewayDevice.ManagementServer.Username</Name>
        \\          <Notification>1</Notification>
        \\          <AccessList soapenc:arrayType="xsd:string[0]">
        \\          </AccessList>
        \\        </ParameterAttributeStruct>
        \\      </ParameterList>
        \\    </cwmp:GetParameterAttributesResponse>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .GetParameterAttributesResponse => |rpc| {
            try std.testing.expectEqual(@as(usize, 2), rpc.parameter_list.items.len);
            try std.testing.expectEqualStrings("InternetGatewayDevice.ManagementServer.URL", rpc.parameter_list.items[0].name);
            try std.testing.expectEqual(@as(u32, 0), rpc.parameter_list.items[0].notification);
            try std.testing.expectEqual(@as(usize, 1), rpc.parameter_list.items[0].access_list.items.len);
            try std.testing.expectEqualStrings("Subscriber", rpc.parameter_list.items[0].access_list.items[0]);
            try std.testing.expectEqualStrings("InternetGatewayDevice.ManagementServer.Username", rpc.parameter_list.items[1].name);
            try std.testing.expectEqual(@as(u32, 1), rpc.parameter_list.items[1].notification);
            try std.testing.expectEqual(@as(usize, 0), rpc.parameter_list.items[1].access_list.items.len);
        },
        else => return error.UnexpectedBody,
    }
}

test "serialize GetParameterAttributesResponse" {
    const cwmpModel = cwmp.cwmpModel;
    const cwmpRPC = cwmp.cwmpRPC;

    var access_list_1 = std.ArrayList([]const u8).empty;
    try access_list_1.append(std.testing.allocator, try std.testing.allocator.dupe(u8, "Admin"));

    const access_list_2 = std.ArrayList([]const u8).empty;

    var parameter_list = std.ArrayList(cwmpModel.ParameterAttributeStruct).empty;
    try parameter_list.append(std.testing.allocator, .{
        .name = try std.testing.allocator.dupe(u8, "Device.ManagementServer.URL"),
        .notification = 0,
        .access_list = access_list_1,
    });
    try parameter_list.append(std.testing.allocator, .{
        .name = try std.testing.allocator.dupe(u8, "Device.ManagementServer.Password"),
        .notification = 2,
        .access_list = access_list_2,
    });

    var gpa_resp = cwmpRPC.GetParameterAttributesResponse{
        .parameter_list = parameter_list,
    };
    defer {
        for (gpa_resp.parameter_list.items) |*item| item.deinit(std.testing.allocator);
        gpa_resp.parameter_list.deinit(std.testing.allocator);
    }

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try cwmpRPC.encodeGetParameterAttributesResponse(&xml_writer, gpa_resp);

    const output = bytes.written();
    const expected =
        \\<GetParameterAttributesResponse>
        \\  <ParameterList soapenc:arrayType="cwmp:ParameterAttributeStruct[2]">
        \\    <ParameterAttributeStruct>
        \\      <Name>Device.ManagementServer.URL</Name>
        \\      <Notification>0</Notification>
        \\      <AccessList soapenc:arrayType="xsd:string[1]">
        \\        <string>Admin</string>
        \\      </AccessList>
        \\    </ParameterAttributeStruct>
        \\    <ParameterAttributeStruct>
        \\      <Name>Device.ManagementServer.Password</Name>
        \\      <Notification>2</Notification>
        \\      <AccessList soapenc:arrayType="xsd:string[0]">
        \\      </AccessList>
        \\    </ParameterAttributeStruct>
        \\  </ParameterList>
        \\</GetParameterAttributesResponse>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "serialize Download" {
    const cwmpRPC = cwmp.cwmpRPC;

    const dl = cwmpRPC.Download{
        .command_key = "dl-key-001",
        .file_type = "1 Firmware Upgrade Image",
        .url = "http://example.com/firmware.bin",
        .username = "admin",
        .password = "secret",
        .file_size = 1048576,
        .target_file_name = "firmware.bin",
        .delay_seconds = 30,
        .success_url = "http://example.com/success",
        .failure_url = "http://example.com/failure",
    };

    var bytes: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer bytes.deinit();
    var xml_writer: xml.Writer = .init(std.testing.allocator, &bytes.writer, .{ .indent = "  " });
    defer xml_writer.deinit();

    try cwmpRPC.encodeDownload(&xml_writer, dl);

    const output = bytes.written();
    const expected =
        \\<Download>
        \\  <CommandKey>dl-key-001</CommandKey>
        \\  <FileType>1 Firmware Upgrade Image</FileType>
        \\  <URL>http://example.com/firmware.bin</URL>
        \\  <Username>admin</Username>
        \\  <Password>secret</Password>
        \\  <FileSize>1048576</FileSize>
        \\  <TargetFileName>firmware.bin</TargetFileName>
        \\  <DelaySeconds>30</DelaySeconds>
        \\  <SuccessURL>http://example.com/success</SuccessURL>
        \\  <FailureURL>http://example.com/failure</FailureURL>
        \\</Download>
    ;
    try std.testing.expectEqualStrings(expected, output);
}

test "deserialize body - Download" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:Download>
        \\      <CommandKey>dl-key-001</CommandKey>
        \\      <FileType>1 Firmware Upgrade Image</FileType>
        \\      <URL>http://example.com/firmware.bin</URL>
        \\      <Username>admin</Username>
        \\      <Password>secret</Password>
        \\      <FileSize>1048576</FileSize>
        \\      <TargetFileName>firmware.bin</TargetFileName>
        \\      <DelaySeconds>30</DelaySeconds>
        \\      <SuccessURL>http://example.com/success</SuccessURL>
        \\      <FailureURL>http://example.com/failure</FailureURL>
        \\    </cwmp:Download>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .Download => |rpc| {
            try std.testing.expectEqualStrings("dl-key-001", rpc.command_key);
            try std.testing.expectEqualStrings("1 Firmware Upgrade Image", rpc.file_type);
            try std.testing.expectEqualStrings("http://example.com/firmware.bin", rpc.url);
            try std.testing.expectEqualStrings("admin", rpc.username);
            try std.testing.expectEqualStrings("secret", rpc.password);
            try std.testing.expectEqual(@as(u32, 1048576), rpc.file_size);
            try std.testing.expectEqualStrings("firmware.bin", rpc.target_file_name);
            try std.testing.expectEqual(@as(u32, 30), rpc.delay_seconds);
            try std.testing.expectEqualStrings("http://example.com/success", rpc.success_url);
            try std.testing.expectEqualStrings("http://example.com/failure", rpc.failure_url);
        },
        else => return error.UnexpectedBody,
    }
}

test "deserialize body - DownloadResponse" {
    const input =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<soap:Envelope
        \\  xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"
        \\  xmlns:cwmp="urn:dslforum-org:cwmp-1-2">
        \\  <soap:Header/>
        \\  <soap:Body>
        \\    <cwmp:DownloadResponse>
        \\      <Status>0</Status>
        \\      <StartTime>2024-01-15T10:30:00</StartTime>
        \\      <CompleteTime>2024-01-15T10:35:00</CompleteTime>
        \\    </cwmp:DownloadResponse>
        \\  </soap:Body>
        \\</soap:Envelope>
    ;
    var buffer: [input.len]u8 = input.*;
    var reader: std.Io.Reader = .fixed(&buffer);
    var env = try soap.deserializeSoapEnvelope(std.testing.allocator, &reader);
    defer env.deinit();

    const body = env.body orelse return error.MissingBody;
    switch (body) {
        .DownloadResponse => |rpc| {
            try std.testing.expectEqual(@as(u32, 0), rpc.status);
            try std.testing.expectEqualStrings("2024-01-15T10:30:00", rpc.start_time);
            try std.testing.expectEqualStrings("2024-01-15T10:35:00", rpc.complete_time);
        },
        else => return error.UnexpectedBody,
    }
}
