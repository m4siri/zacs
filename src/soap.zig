const std = @import("std");
const xml = @import("xml");
const cwmp = @import("cwmp");

const cwmpHeader = cwmp.cwmpHeader;
const cwmpRPC = cwmp.cwmpRPC;
const cwmpFault = cwmp.cwmpFault;

const SOAP_ENVELOPE = "http://schemas.xmlsoap.org/soap/envelope/";
const SOAP_ENCODING = "http://schemas.xmlsoap.org/soap/encoding/";

pub const SoapHeader = union(enum) {
    Id: cwmpHeader.Id,
    HoldRequests: cwmpHeader.HoldRequests,
    SessionTimeout: cwmpHeader.SessionTimeout,
    SupportedCwmpVersions: cwmpHeader.SupportedCwmpVersions,
    UseCwmpVersion: cwmpHeader.UseCwmpVersion,
};

pub const SoapFault = struct {
    faultcode: []const u8,
    faultstring: []const u8,
    detail: ?cwmpFault.Fault,

    pub fn deinit(self: *SoapFault, allocator: std.mem.Allocator) void {
        allocator.free(self.faultcode);
        allocator.free(self.faultstring);
        if (self.detail) |*d| {
            d.deinit(allocator);
        }
    }
};

pub const SoapBody = union(enum) {
    GetRPCMethods,
    GetRPCMethodsResponse: cwmpRPC.GetRPCMethodsResponse,
    GetParameterValues: cwmpRPC.GetParameterValues,
    GetParameterValuesResponse: cwmpRPC.GetParameterValuesResponse,
    SetParameterValues: cwmpRPC.SetParameterValues,
    SetParameterValuesResponse: cwmpRPC.SetParameterValuesResponse,
    AddObject: cwmpRPC.AddObject,
    AddObjectResponse: cwmpRPC.AddObjectResponse,
    DeleteObject: cwmpRPC.DeleteObject,
    DeleteObjectResponse: cwmpRPC.DeleteObjectResponse,
    Inform: cwmpRPC.Inform,
    InformResponse: cwmpRPC.InformResponse,
    ScheduleInform: cwmpRPC.ScheduleInform,
    ScheduleInformResponse: cwmpRPC.ScheduleInformResponse,
    SetParameterAttributes: cwmpRPC.SetParameterAttributes,
    SetParameterAttributesResponse: cwmpRPC.SetParameterAttributesResponse,
    GetParameterNames: cwmpRPC.GetParameterNames,
    GetParameterNamesResponse: cwmpRPC.GetParameterNamesResponse,
    GetParameterAttributes: cwmpRPC.GetParameterAttributes,
    GetParameterAttributesResponse: cwmpRPC.GetParameterAttributesResponse,
    Download: cwmpRPC.Download,
    DownloadResponse: cwmpRPC.DownloadResponse,
    Fault: SoapFault,
};

pub const Envelope = struct {
    allocator: std.mem.Allocator,
    cwmp_version: ?cwmp.Version,
    headers: std.ArrayList(SoapHeader),
    body: ?SoapBody,

    pub fn init(allocator: std.mem.Allocator) Envelope {
        return .{ .allocator = allocator, .cwmp_version = null, .headers = .empty, .body = null };
    }

    pub fn deinit(self: *Envelope) void {
        for (self.headers.items) |*h| {
            switch (h.*) {
                .Id => |id| self.allocator.free(id.value),
                .UseCwmpVersion => |ucv| self.allocator.free(ucv.value),
                else => {},
            }
        }
        if (self.body) |*body| {
            switch (body.*) {
                .GetRPCMethodsResponse => |*rpc| {
                    for (rpc.method_list.items) |item| {
                        self.allocator.free(item);
                    }
                    rpc.method_list.deinit(self.allocator);
                },
                .GetRPCMethods => {},
                .GetParameterValuesResponse => |*rpc| {
                    rpc.parameter_list.deinit(self.allocator);
                },
                .SetParameterValues => |*rpc| {
                    rpc.parameter_list.deinit(self.allocator);
                    self.allocator.free(rpc.parameter_key);
                },
                .SetParameterValuesResponse => {},
                .AddObject => |*rpc| {
                    self.allocator.free(rpc.object_name);
                    self.allocator.free(rpc.parameter_key);
                },
                .AddObjectResponse => {},
                .DeleteObject => |*rpc| {
                    self.allocator.free(rpc.object_name);
                    self.allocator.free(rpc.parameter_key);
                },
                .DeleteObjectResponse => {},
                .Inform => |*rpc| {
                    rpc.device_id.deinit(self.allocator);
                    rpc.event_list.deinit(self.allocator);
                    self.allocator.free(rpc.current_time);
                    rpc.parameter_list.deinit(self.allocator);
                },
                .InformResponse => {},
                .ScheduleInform => |*rpc| {
                    self.allocator.free(rpc.command_key);
                },
                .ScheduleInformResponse => {},
                .SetParameterAttributes => |*rpc| {
                    for (rpc.parameter_list.items) |*item| item.deinit(self.allocator);
                    rpc.parameter_list.deinit(self.allocator);
                    self.allocator.free(rpc.parameter_key);
                },
                .SetParameterAttributesResponse => {},
                .GetParameterNames => |*rpc| {
                    self.allocator.free(rpc.parameter_path);
                },
                .GetParameterNamesResponse => |*rpc| {
                    for (rpc.parameter_list.items) |*item| item.deinit(self.allocator);
                    rpc.parameter_list.deinit(self.allocator);
                },
                .GetParameterAttributes => |*rpc| {
                    for (rpc.parameter_names.items) |item| self.allocator.free(item);
                    rpc.parameter_names.deinit(self.allocator);
                },
                .GetParameterAttributesResponse => |*rpc| {
                    for (rpc.parameter_list.items) |*item| item.deinit(self.allocator);
                    rpc.parameter_list.deinit(self.allocator);
                },
                .Download => |*rpc| {
                    self.allocator.free(rpc.command_key);
                    self.allocator.free(rpc.file_type);
                    self.allocator.free(rpc.url);
                    self.allocator.free(rpc.username);
                    self.allocator.free(rpc.password);
                    self.allocator.free(rpc.target_file_name);
                    self.allocator.free(rpc.success_url);
                    self.allocator.free(rpc.failure_url);
                },
                .DownloadResponse => |*rpc| {
                    self.allocator.free(rpc.start_time);
                    self.allocator.free(rpc.complete_time);
                },
                .Fault => |*fault| {
                    fault.deinit(self.allocator);
                },
                else => {},
            }
        }
        self.headers.deinit(self.allocator);
    }

    inline fn set_cwmp_version(self: *Envelope, ns: []const u8) void {
        if (self.cwmp_version == null) {
            if (std.mem.eql(u8, ns, "urn:dslforum-org:cwmp-1-0")) {
                self.cwmp_version = .@"1_0";
            } else if (std.mem.eql(u8, ns, "urn:dslforum-org:cwmp-1-1")) {
                self.cwmp_version = .@"1_1";
            } else if (std.mem.eql(u8, ns, "urn:dslforum-org:cwmp-1-2")) {
                self.cwmp_version = .@"1_2";
            }
        }
    }

    inline fn in_current_version(self: *Envelope, element: xml.PrefixedQName) bool {
        const version = self.cwmp_version orelse {
            return false;
        };

        if (std.mem.eql(u8, element.local, "ID")) {
            return true;
        }

        if (std.mem.eql(u8, element.local, "HoldRequests")) {
            return true;
        }

        if (std.mem.eql(u8, element.local, "SessionTimeout")) {
            return switch (version) {
                .@"1_2" => true,
                else => false,
            };
        }

        if (std.mem.eql(u8, element.local, "SupportedCWMPVersions")) {
            return switch (version) {
                .@"1_2" => true,
                else => false,
            };
        }

        if (std.mem.eql(u8, element.local, "UseCWMPVersion")) {
            return switch (version) {
                .@"1_2" => true,
                else => false,
            };
        }

        return false;
    }

    fn deserialize(self: *Envelope, reader: *xml.Reader) !void {
        while (true) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const elem = reader.elementNameNs();
                    if (std.mem.eql(u8, elem.local, "Header") and std.mem.eql(u8, elem.ns, SOAP_ENVELOPE)) {
                        _ = try self.deserialize_header(reader);
                    } else if (std.mem.eql(u8, elem.local, "Body") and std.mem.eql(u8, elem.ns, SOAP_ENVELOPE)) {
                        _ = try self.deserialize_body(reader);
                    }
                },
                .eof => break,
                else => {},
            }
        }
    }

    fn deserialize_header(self: *Envelope, reader: *xml.Reader) !void {
        while (true) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const elem = reader.elementNameNs();
                    self.set_cwmp_version(elem.ns);

                    if (std.mem.eql(u8, elem.local, "ID") and self.in_current_version(elem)) {
                        const index = reader.attributeIndexNs(SOAP_ENVELOPE, "mustUnderstand") orelse {
                            continue;
                        };
                        const attribute_value = try reader.attributeValue(index);
                        const header = SoapHeader{ .Id = .{ .must_understand = try parseBool(attribute_value), .value = try self.allocator.dupe(u8, try reader.readElementText()) } };
                        try self.headers.append(self.allocator, header);
                    } else if (std.mem.eql(u8, elem.local, "HoldRequests") and self.in_current_version(elem)) {
                        const index = reader.attributeIndexNs(SOAP_ENVELOPE, "mustUnderstand") orelse {
                            continue;
                        };
                        const attribute_value = try reader.attributeValue(index);
                        var header = SoapHeader{ .HoldRequests = .{ .must_understand = try parseBool(attribute_value), .value = undefined } };
                        const text = try reader.readElementText();
                        header.HoldRequests.value = try parseBool(text);
                        try self.headers.append(self.allocator, header);
                    } else if (std.mem.eql(u8, elem.local, "SessionTimeout") and self.in_current_version(elem)) {
                        const index = reader.attributeIndexNs(SOAP_ENVELOPE, "mustUnderstand") orelse null;
                        var header = SoapHeader{ .SessionTimeout = .{ .must_understand = null, .value = undefined } };
                        if (index) |i| {
                            header.SessionTimeout.must_understand = try parseBool(try reader.attributeValue(i));
                        }
                        const text = try reader.readElementText();
                        header.SessionTimeout.value = try std.fmt.parseInt(u32, text, 10);
                        try self.headers.append(self.allocator, header);
                    } else if (std.mem.eql(u8, elem.local, "SupportedCWMPVersions") and self.in_current_version(elem)) {
                        const index = reader.attributeIndexNs(SOAP_ENVELOPE, "mustUnderstand") orelse null;
                        var header = SoapHeader{ .SupportedCwmpVersions = .{ .must_understand = null, .value = undefined } };
                        if (index) |i| {
                            header.SupportedCwmpVersions.must_understand = try parseBool(try reader.attributeValue(i));
                        }

                        header.SupportedCwmpVersions.value = try reader.readElementText();
                        try self.headers.append(self.allocator, header);
                    } else if (std.mem.eql(u8, elem.local, "UseCWMPVersion") and self.in_current_version(elem)) {
                        const index = reader.attributeIndexNs(SOAP_ENVELOPE, "mustUnderstand") orelse {
                            continue;
                        };
                        const attribute_value = try reader.attributeValue(index);
                        const header = SoapHeader{ .UseCwmpVersion = .{ .must_understand = try parseBool(attribute_value), .value = try self.allocator.dupe(u8, try reader.readElementText()) } };
                        try self.headers.append(self.allocator, header);
                    }
                },
                .element_end => {
                    const elem = reader.elementNameNs();
                    if (std.mem.eql(u8, elem.local, "Header") and std.mem.eql(u8, elem.ns, SOAP_ENVELOPE)) {
                        break;
                    }
                },
                .eof => break,
                else => {},
            }
        }
    }

    fn deserialize_body(self: *Envelope, reader: *xml.Reader) !void {
        while (true) {
            if (self.body != null) {
                break;
            }
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const elem = reader.elementNameNs();
                    self.set_cwmp_version(elem.ns);
                    if (std.mem.eql(u8, elem.local, "GetRPCMethods")) {
                        self.body = .GetRPCMethods;
                    } else if (std.mem.eql(u8, elem.local, "GetRPCMethodsResponse")) {
                        const rpc = try cwmpRPC.decodeGetRPCMethodsResponse(reader, self.allocator);
                        self.body = .{ .GetRPCMethodsResponse = rpc };
                    } else if (std.mem.eql(u8, elem.local, "GetParameterValuesResponse")) {
                        const rpc = try cwmpRPC.decodeGetParameterValuesResponse(reader, self.allocator);
                        self.body = .{ .GetParameterValuesResponse = rpc };
                    } else if (std.mem.eql(u8, elem.local, "SetParameterValuesResponse")) {
                        const rpc = try cwmpRPC.decodeSetParameterValuesResponse(reader);
                        self.body = .{ .SetParameterValuesResponse = rpc };
                    } else if (std.mem.eql(u8, elem.local, "AddObjectResponse")) {
                        const rpc = try cwmpRPC.decodeAddObjectResponse(reader);
                        self.body = .{ .AddObjectResponse = rpc };
                    } else if (std.mem.eql(u8, elem.local, "DeleteObjectResponse")) {
                        const rpc = try cwmpRPC.decodeDeleteObjectResponse(reader);
                        self.body = .{ .DeleteObjectResponse = rpc };
                    } else if (std.mem.eql(u8, elem.local, "Inform")) {
                        const rpc = try cwmpRPC.decodeInform(reader, self.allocator);
                        self.body = .{ .Inform = rpc };
                    } else if (std.mem.eql(u8, elem.local, "InformResponse")) {
                        const rpc = try cwmpRPC.decodeInformResponse(reader);
                        self.body = .{ .InformResponse = rpc };
                    } else if (std.mem.eql(u8, elem.local, "ScheduleInform")) {
                        const rpc = try cwmpRPC.decodeScheduleInform(reader, self.allocator);
                        self.body = .{ .ScheduleInform = rpc };
                    } else if (std.mem.eql(u8, elem.local, "ScheduleInformResponse")) {
                        self.body = .{ .ScheduleInformResponse = .{} };
                    } else if (std.mem.eql(u8, elem.local, "SetParameterAttributes")) {
                        const rpc = try cwmpRPC.decodeSetParameterAttributes(reader, self.allocator);
                        self.body = .{ .SetParameterAttributes = rpc };
                    } else if (std.mem.eql(u8, elem.local, "SetParameterAttributesResponse")) {
                        const rpc = try cwmpRPC.decodeSetParameterAttributesResponse(reader);
                        self.body = .{ .SetParameterAttributesResponse = rpc };
                    } else if (std.mem.eql(u8, elem.local, "GetParameterNames")) {
                        const rpc = try cwmpRPC.decodeGetParameterNames(reader, self.allocator);
                        self.body = .{ .GetParameterNames = rpc };
                    } else if (std.mem.eql(u8, elem.local, "GetParameterNamesResponse")) {
                        const rpc = try cwmpRPC.decodeGetParameterNamesResponse(reader, self.allocator);
                        self.body = .{ .GetParameterNamesResponse = rpc };
                    } else if (std.mem.eql(u8, elem.local, "GetParameterAttributes")) {
                        const rpc = try cwmpRPC.decodeGetParameterAttributes(reader, self.allocator);
                        self.body = .{ .GetParameterAttributes = rpc };
                    } else if (std.mem.eql(u8, elem.local, "GetParameterAttributesResponse")) {
                        const rpc = try cwmpRPC.decodeGetParameterAttributesResponse(reader, self.allocator);
                        self.body = .{ .GetParameterAttributesResponse = rpc };
                    } else if (std.mem.eql(u8, elem.local, "Download")) {
                        const rpc = try cwmpRPC.decodeDownload(reader, self.allocator);
                        self.body = .{ .Download = rpc };
                    } else if (std.mem.eql(u8, elem.local, "DownloadResponse")) {
                        const rpc = try cwmpRPC.decodeDownloadResponse(reader, self.allocator);
                        self.body = .{ .DownloadResponse = rpc };
                    } else if (std.mem.eql(u8, elem.local, "Fault") and std.mem.eql(u8, elem.ns, SOAP_ENVELOPE)) {
                        const fault = try decodeSoapFault(reader, self.allocator);
                        self.body = .{ .Fault = fault };
                    }
                },
                .eof => break,
                else => {},
            }
        }
    }
};

fn parseBool(s: []const u8) !bool {
    if (std.mem.eql(u8, s, "1") or std.mem.eql(u8, s, "true")) return true;
    if (std.mem.eql(u8, s, "0") or std.mem.eql(u8, s, "false")) return false;
    return error.InvalidBoolValue;
}

fn decodeSoapFault(reader: *xml.Reader, allocator: std.mem.Allocator) !SoapFault {
    var faultcode: ?[]const u8 = null;
    var faultstring: ?[]const u8 = null;
    var detail: ?cwmpFault.Fault = null;
    errdefer {
        if (faultcode) |fc| allocator.free(fc);
        if (faultstring) |fs| allocator.free(fs);
        if (detail) |*d| d.deinit(allocator);
    }

    var depth: u32 = 1;
    while (depth > 0) {
        const token = try reader.read();
        switch (token) {
            .element_start => {
                const child = reader.elementNameNs();
                if (depth == 1) {
                    if (std.mem.eql(u8, child.local, "faultcode")) {
                        faultcode = try reader.readElementTextAlloc(allocator);
                    } else if (std.mem.eql(u8, child.local, "faultstring")) {
                        faultstring = try reader.readElementTextAlloc(allocator);
                    } else if (std.mem.eql(u8, child.local, "detail")) {
                        detail = try decodeFaultDetail(reader, allocator);
                    } else {
                        depth += 1;
                    }
                } else {
                    depth += 1;
                }
            },
            .element_end => {
                depth -= 1;
            },
            .eof => return error.UnexpectedEof,
            else => {},
        }
    }

    if (faultcode == null) return error.MissingFaultCode;
    if (faultstring == null) return error.MissingFaultString;

    return .{
        .faultcode = faultcode.?,
        .faultstring = faultstring.?,
        .detail = detail,
    };
}

fn decodeFaultDetail(reader: *xml.Reader, allocator: std.mem.Allocator) !cwmpFault.Fault {
    while (true) {
        const token = try reader.read();
        switch (token) {
            .element_start => {
                const elem = reader.elementNameNs();
                if (std.mem.eql(u8, elem.local, "Fault")) {
                    return try cwmpFault.decodeFault(reader, allocator);
                }
            },
            .element_end => break,
            .eof => return error.UnexpectedEof,
            else => {},
        }
    }
    return error.InvalidFaultDetail;
}

pub fn deserializeSoapEnvelope(allocator: std.mem.Allocator, input: *std.Io.Reader) !Envelope {
    var stream: xml.Reader.Streaming = .init(allocator, input, .{});
    defer stream.deinit();

    var reader = &stream.interface;
    var envelope: Envelope = .init(allocator);

    while (true) {
        const token = try reader.read();
        switch (token) {
            .element_start => {
                const elem = reader.elementNameNs();
                if (std.mem.eql(u8, elem.local, "Envelope") and std.mem.eql(u8, elem.ns, SOAP_ENVELOPE)) {
                    _ = try envelope.deserialize(reader);
                }
            },
            .xml_declaration => {},
            .eof => break,
            else => {},
        }
    }

    return envelope;
}

fn cwmpVersionNs(version: cwmp.Version) []const u8 {
    return switch (version) {
        .@"1_0" => "urn:dslforum-org:cwmp-1-0",
        .@"1_1" => "urn:dslforum-org:cwmp-1-1",
        .@"1_2" => "urn:dslforum-org:cwmp-1-2",
    };
}

fn boolStr(v: bool) []const u8 {
    return if (v) "1" else "0";
}

fn serializeHeader(writer: *xml.Writer, header: SoapHeader) !void {
    switch (header) {
        .Id => |id| {
            try writer.elementStart("cwmp:ID");
            try writer.attribute("soapenv:mustUnderstand", boolStr(id.must_understand));
            try writer.text(id.value);
            try writer.elementEnd();
        },
        .HoldRequests => |hr| {
            try writer.elementStart("cwmp:HoldRequests");
            try writer.attribute("soapenv:mustUnderstand", boolStr(hr.must_understand));
            try writer.text(boolStr(hr.value));
            try writer.elementEnd();
        },
        .SessionTimeout => |st| {
            try writer.elementStart("cwmp:SessionTimeout");
            if (st.must_understand) |mu| {
                try writer.attribute("soapenv:mustUnderstand", boolStr(mu));
            }
            var buf: [16]u8 = undefined;
            const val_str = std.fmt.bufPrint(&buf, "{d}", .{st.value}) catch unreachable;
            try writer.text(val_str);
            try writer.elementEnd();
        },
        .SupportedCwmpVersions => |scv| {
            try writer.elementStart("cwmp:SupportedCWMPVersions");
            if (scv.must_understand) |mu| {
                try writer.attribute("soapenv:mustUnderstand", boolStr(mu));
            }
            try writer.text(scv.value);
            try writer.elementEnd();
        },
        .UseCwmpVersion => |ucv| {
            try writer.elementStart("cwmp:UseCWMPVersion");
            try writer.attribute("soapenv:mustUnderstand", boolStr(ucv.must_understand));
            try writer.text(ucv.value);
            try writer.elementEnd();
        },
    }
}

fn serializeBody(writer: *xml.Writer, body: SoapBody) !void {
    switch (body) {
        .GetRPCMethods => {
            try writer.elementStart("cwmp:GetRPCMethods");
            try writer.elementEnd();
        },
        .GetParameterValues => |rpc| try cwmpRPC.encodeGetParameterValues(writer, rpc),
        .SetParameterValues => |rpc| try cwmpRPC.encodeSetParameterValues(writer, rpc),
        .AddObject => |rpc| try cwmpRPC.encodeAddObject(writer, rpc),
        .DeleteObject => |rpc| try cwmpRPC.encodeDeleteObject(writer, rpc),
        .InformResponse => |rpc| try cwmpRPC.encodeInformResponse(writer, rpc),
        .ScheduleInform => |rpc| try cwmpRPC.encodeScheduleInform(writer, rpc),
        .SetParameterAttributes => |rpc| try cwmpRPC.encodeSetParameterAttributes(writer, rpc),
        .GetParameterNames => |rpc| try cwmpRPC.encodeGetParameterNames(writer, rpc),
        .GetParameterNamesResponse => |rpc| try cwmpRPC.encodeGetParameterNamesResponse(writer, rpc),
        .GetParameterAttributes => |rpc| try cwmpRPC.encodeGetParameterAttributes(writer, rpc),
        .GetParameterAttributesResponse => |rpc| try cwmpRPC.encodeGetParameterAttributesResponse(writer, rpc),
        .Download => |rpc| try cwmpRPC.encodeDownload(writer, rpc),
        .Fault => |fault| try serializeSoapFault(writer, fault),
        else => {},
    }
}

fn serializeSoapFault(writer: *xml.Writer, fault: SoapFault) !void {
    try writer.elementStart("soapenv:Fault");

    try writer.elementStart("faultcode");
    try writer.text(fault.faultcode);
    try writer.elementEnd();

    try writer.elementStart("faultstring");
    try writer.text(fault.faultstring);
    try writer.elementEnd();

    if (fault.detail) |d| {
        try writer.elementStart("detail");
        try cwmpFault.encodeFault(writer, d);
        try writer.elementEnd();
    }

    try writer.elementEnd();
}

pub fn serializeSoapEnvelope(writer: *xml.Writer, envelope: Envelope) !void {
    try writer.xmlDeclaration("UTF-8", null);

    try writer.bindNs("soapenv", SOAP_ENVELOPE);
    try writer.bindNs("soapenc", SOAP_ENCODING);
    try writer.bindNs("cwmp", cwmpVersionNs(envelope.cwmp_version orelse .@"1_0"));
    try writer.bindNs("xsd", "http://www.w3.org/2001/XMLSchema");
    try writer.bindNs("xsi", "http://www.w3.org/2001/XMLSchema-instance");

    try writer.elementStart("soapenv:Envelope");

    try writer.elementStart("soapenv:Header");
    for (envelope.headers.items) |header| {
        try serializeHeader(writer, header);
    }
    try writer.elementEnd();

    try writer.elementStart("soapenv:Body");
    if (envelope.body) |body| {
        try serializeBody(writer, body);
    }
    try writer.elementEnd();

    try writer.elementEnd();
}
