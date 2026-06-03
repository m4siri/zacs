const xml = @import("xml");
const std = @import("std");

const SOAP_ENVELOPE = "http://schemas.xmlsoap.org/soap/envelope/";
const SOAP_ENCODING = "http://schemas.xmlsoap.org/soap/encoding/";

pub const Version = enum {
    @"1_0",
    @"1_1",
    @"1_2",
};

pub const cwmpHeader = struct {
    pub const Id = struct { must_understand: bool, value: []const u8 };

    pub const HoldRequests = struct { must_understand: bool, value: bool };

    pub const SessionTimeout = struct { must_understand: ?bool, value: u32 };

    pub const SupportedCwmpVersions = struct { must_understand: ?bool, value: []const u8 };

    pub const UseCwmpVersion = struct { must_understand: bool, value: []const u8 };
};

pub const cwmpModel = struct {
    pub const ParameterList = struct {
        parameters: std.ArrayList(ParameterValueStruct),

        pub fn deinit(self: *ParameterList, allocator: std.mem.Allocator) void {
            for (self.parameters.items) |item| {
                allocator.free(item.name);
                allocator.free(item.value.content);
                if (item.value.type) |t| allocator.free(t);
            }
            self.parameters.deinit(allocator);
        }
    };

    pub const ParameterValueStruct = struct { name: []const u8, value: Value };

    pub const Value = struct { content: []const u8, type: ?[]const u8 };

    pub const DeviceId = struct {
        manufacturer: []const u8,
        oui: []const u8,
        product_class: []const u8,
        serial_number: []const u8,

        pub fn deinit(self: *DeviceId, allocator: std.mem.Allocator) void {
            allocator.free(self.manufacturer);
            allocator.free(self.oui);
            allocator.free(self.product_class);
            allocator.free(self.serial_number);
        }
    };

    pub const EventStruct = struct { event_code: []const u8, command_key: []const u8 };

    pub const EventList = struct {
        events: std.ArrayList(EventStruct),

        pub fn deinit(self: *EventList, allocator: std.mem.Allocator) void {
            for (self.events.items) |item| {
                allocator.free(item.event_code);
                allocator.free(item.command_key);
            }
            self.events.deinit(allocator);
        }
    };

    pub const ParameterAttributeStruct = struct {
        name: []const u8,
        notification: u32,
        access_list: std.ArrayList([]const u8),

        pub fn deinit(self: *ParameterAttributeStruct, allocator: std.mem.Allocator) void {
            allocator.free(self.name);
            for (self.access_list.items) |item| allocator.free(item);
            self.access_list.deinit(allocator);
        }
    };

    pub const SetParameterAttributesStruct = struct {
        name: []const u8,
        notification_change: bool,
        notification: u32,
        access_list_change: bool,
        access_list: std.ArrayList([]const u8),

        pub fn deinit(self: *SetParameterAttributesStruct, allocator: std.mem.Allocator) void {
            allocator.free(self.name);
            for (self.access_list.items) |item| allocator.free(item);
            self.access_list.deinit(allocator);
        }
    };

    pub const ParameterInfoStruct = struct {
        name: []const u8,
        writable: bool,

        pub fn deinit(self: *ParameterInfoStruct, allocator: std.mem.Allocator) void {
            allocator.free(self.name);
        }
    };
};

pub const cwmpRPC = struct {
    pub const GetParameterValues = struct { parameter_names: std.ArrayList([]const u8) };
    pub const GetRPCMethodsResponse = struct { method_list: std.ArrayList([]const u8) };
    pub const GetParameterValuesResponse = struct { parameter_list: cwmpModel.ParameterList };
    pub const SetParameterValues = struct { parameter_list: cwmpModel.ParameterList, parameter_key: []const u8 };
    pub const SetParameterValuesResponse = struct { status: u32 };
    pub const AddObject = struct { object_name: []const u8, parameter_key: []const u8 };
    pub const AddObjectResponse = struct { instance_number: u32, status: u32 };
    pub const DeleteObject = struct { object_name: []const u8, parameter_key: []const u8 };
    pub const DeleteObjectResponse = struct { status: u32 };
    pub const Inform = struct {
        device_id: cwmpModel.DeviceId,
        event_list: cwmpModel.EventList,
        max_envelopes: u32,
        current_time: []const u8,
        retry_count: u32,
        parameter_list: cwmpModel.ParameterList,
    };
    pub const InformResponse = struct { max_envelopes: u32 };
    pub const ScheduleInform = struct { command_key: []const u8, delay_seconds: u32 };
    pub const ScheduleInformResponse = struct {};
    pub const SetParameterAttributes = struct { parameter_list: std.ArrayList(cwmpModel.SetParameterAttributesStruct), parameter_key: []const u8 };
    pub const SetParameterAttributesResponse = struct { status: u32 };
    pub const GetParameterNames = struct { parameter_path: []const u8, next_level: bool };
    pub const GetParameterNamesResponse = struct { parameter_list: std.ArrayList(cwmpModel.ParameterInfoStruct) };
    pub const GetParameterAttributes = struct { parameter_names: std.ArrayList([]const u8) };
    pub const GetParameterAttributesResponse = struct { parameter_list: std.ArrayList(cwmpModel.ParameterAttributeStruct) };
    pub const Download = struct {
        command_key: []const u8,
        file_type: []const u8,
        url: []const u8,
        username: []const u8,
        password: []const u8,
        file_size: u32,
        target_file_name: []const u8,
        delay_seconds: u32,
        success_url: []const u8,
        failure_url: []const u8,
    };
    pub const DownloadResponse = struct {
        status: u32,
        start_time: []const u8,
        complete_time: []const u8,
    };

    fn decodeMethodList(reader: *xml.Reader, allocator: std.mem.Allocator) !std.ArrayList([]const u8) {
        const idx = reader.attributeIndexNs(SOAP_ENCODING, "arrayType") orelse {
            return error.ExpectedAttributeArrayType;
        };
        const attr_value = try reader.attributeValue(idx);

        const len = parseArrayLength(attr_value) orelse {
            return error.InvalidArrayType;
        };

        var method_list = try std.ArrayList([]const u8).initCapacity(allocator, len);
        errdefer {
            for (method_list.items) |item| allocator.free(item);
            method_list.deinit(allocator);
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const inner_token = try reader.read();
            switch (inner_token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and
                        std.mem.eql(u8, child.local, "string") and
                        child.ns.len == 0)
                    {
                        const text = try reader.readElementTextAlloc(allocator);
                        try method_list.append(allocator, text);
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

        if (method_list.items.len != len) return error.ArrayLengthMismatch;
        return method_list;
    }

    fn decodeValue(reader: *xml.Reader, allocator: std.mem.Allocator) !cwmpModel.Value {
        const XSI_NS = "http://www.w3.org/2001/XMLSchema-instance";
        const type_attr = if (reader.attributeIndexNs(XSI_NS, "type")) |idx|
            try reader.attributeValue(idx)
        else
            null;

        const type_dup = if (type_attr) |t| try allocator.dupe(u8, t) else null;
        errdefer if (type_dup) |t| allocator.free(t);

        const content = try reader.readElementTextAlloc(allocator);
        errdefer allocator.free(content);

        return .{ .content = content, .type = type_dup };
    }

    fn decodeParameterValueStruct(reader: *xml.Reader, allocator: std.mem.Allocator) !cwmpModel.ParameterValueStruct {
        var name: ?[]const u8 = null;
        var value: ?cwmpModel.Value = null;
        errdefer {
            if (name) |n| allocator.free(n);
            if (value) |v| {
                allocator.free(v.content);
                if (v.type) |t| allocator.free(t);
            }
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and child.ns.len == 0) {
                        if (std.mem.eql(u8, child.local, "Name")) {
                            name = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "Value")) {
                            value = try decodeValue(reader, allocator);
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

        if (name == null) return error.MissingName;
        if (value == null) return error.MissingValue;

        return .{ .name = name.?, .value = value.? };
    }

    fn decodeParameterList(reader: *xml.Reader, allocator: std.mem.Allocator) !cwmpModel.ParameterList {
        const idx = reader.attributeIndexNs(SOAP_ENCODING, "arrayType") orelse {
            return error.ExpectedAttributeArrayType;
        };
        const attr_value = try reader.attributeValue(idx);

        const len = parseArrayLength(attr_value) orelse {
            return error.InvalidArrayType;
        };

        var parameters = try std.ArrayList(cwmpModel.ParameterValueStruct).initCapacity(allocator, len);
        errdefer {
            for (parameters.items) |item| {
                allocator.free(item.name);
                allocator.free(item.value.content);
                if (item.value.type) |t| allocator.free(t);
            }
            parameters.deinit(allocator);
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const inner_token = try reader.read();
            switch (inner_token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and
                        std.mem.eql(u8, child.local, "ParameterValueStruct") and
                        child.ns.len == 0)
                    {
                        const pvs = try decodeParameterValueStruct(reader, allocator);
                        try parameters.append(allocator, pvs);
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

        if (parameters.items.len != len) return error.ArrayLengthMismatch;
        return .{ .parameters = parameters };
    }

    pub fn decodeGetRPCMethodsResponse(reader: *xml.Reader, allocator: std.mem.Allocator) !GetRPCMethodsResponse {
        while (true) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const elem = reader.elementNameNs();
                    if (std.mem.eql(u8, elem.local, "MethodList")) {
                        const method_list = try decodeMethodList(reader, allocator);
                        return .{ .method_list = method_list };
                    }
                },
                .eof => return error.UnexpectedEof,
                else => {},
            }
        }

        return error.InvalidChildren;
    }

    pub fn decodeGetParameterValuesResponse(reader: *xml.Reader, allocator: std.mem.Allocator) !GetParameterValuesResponse {
        while (true) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const elem = reader.elementNameNs();
                    if (std.mem.eql(u8, elem.local, "ParameterList")) {
                        const parameter_list = try decodeParameterList(reader, allocator);
                        return .{ .parameter_list = parameter_list };
                    }
                },
                .eof => return error.UnexpectedEof,
                else => {},
            }
        }

        return error.InvalidChildren;
    }

    pub fn decodeSetParameterValuesResponse(reader: *xml.Reader) !SetParameterValuesResponse {
        while (true) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const elem = reader.elementNameNs();
                    if (std.mem.eql(u8, elem.local, "Status")) {
                        const text = try reader.readElementText();
                        const status = try std.fmt.parseInt(u32, text, 10);
                        return .{ .status = status };
                    }
                },
                .eof => return error.UnexpectedEof,
                else => {},
            }
        }

        return error.InvalidChildren;
    }

    pub fn decodeAddObjectResponse(reader: *xml.Reader) !AddObjectResponse {
        var instance_number: ?u32 = null;
        var status: ?u32 = null;

        while (true) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const elem = reader.elementNameNs();
                    if (std.mem.eql(u8, elem.local, "InstanceNumber")) {
                        const text = try reader.readElementText();
                        instance_number = try std.fmt.parseInt(u32, text, 10);
                    } else if (std.mem.eql(u8, elem.local, "Status")) {
                        const text = try reader.readElementText();
                        status = try std.fmt.parseInt(u32, text, 10);
                    }
                },
                .element_end => {
                    if (instance_number != null and status != null) {
                        return .{ .instance_number = instance_number.?, .status = status.? };
                    }
                },
                .eof => return error.UnexpectedEof,
                else => {},
            }
        }

        return error.InvalidChildren;
    }

    pub fn decodeDeleteObjectResponse(reader: *xml.Reader) !DeleteObjectResponse {
        while (true) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const elem = reader.elementNameNs();
                    if (std.mem.eql(u8, elem.local, "Status")) {
                        const text = try reader.readElementText();
                        const status = try std.fmt.parseInt(u32, text, 10);
                        return .{ .status = status };
                    }
                },
                .eof => return error.UnexpectedEof,
                else => {},
            }
        }

        return error.InvalidChildren;
    }

    fn decodeDeviceId(reader: *xml.Reader, allocator: std.mem.Allocator) !cwmpModel.DeviceId {
        var manufacturer: ?[]const u8 = null;
        var oui: ?[]const u8 = null;
        var product_class: ?[]const u8 = null;
        var serial_number: ?[]const u8 = null;
        errdefer {
            if (manufacturer) |m| allocator.free(m);
            if (oui) |o| allocator.free(o);
            if (product_class) |p| allocator.free(p);
            if (serial_number) |s| allocator.free(s);
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and child.ns.len == 0) {
                        if (std.mem.eql(u8, child.local, "Manufacturer")) {
                            manufacturer = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "OUI")) {
                            oui = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "ProductClass")) {
                            product_class = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "SerialNumber")) {
                            serial_number = try reader.readElementTextAlloc(allocator);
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

        if (manufacturer == null) return error.MissingManufacturer;
        if (oui == null) return error.MissingOui;
        if (product_class == null) return error.MissingProductClass;
        if (serial_number == null) return error.MissingSerialNumber;

        return .{
            .manufacturer = manufacturer.?,
            .oui = oui.?,
            .product_class = product_class.?,
            .serial_number = serial_number.?,
        };
    }

    fn decodeEventStruct(reader: *xml.Reader, allocator: std.mem.Allocator) !cwmpModel.EventStruct {
        var event_code: ?[]const u8 = null;
        var command_key: ?[]const u8 = null;
        errdefer {
            if (event_code) |e| allocator.free(e);
            if (command_key) |c| allocator.free(c);
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and child.ns.len == 0) {
                        if (std.mem.eql(u8, child.local, "EventCode")) {
                            event_code = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "CommandKey")) {
                            command_key = try reader.readElementTextAlloc(allocator);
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

        if (event_code == null) return error.MissingEventCode;
        if (command_key == null) return error.MissingCommandKey;

        return .{ .event_code = event_code.?, .command_key = command_key.? };
    }

    fn decodeEventList(reader: *xml.Reader, allocator: std.mem.Allocator) !cwmpModel.EventList {
        const idx = reader.attributeIndexNs(SOAP_ENCODING, "arrayType") orelse {
            return error.ExpectedAttributeArrayType;
        };
        const attr_value = try reader.attributeValue(idx);

        const len = parseArrayLength(attr_value) orelse {
            return error.InvalidArrayType;
        };

        var events = try std.ArrayList(cwmpModel.EventStruct).initCapacity(allocator, len);
        errdefer {
            for (events.items) |item| {
                allocator.free(item.event_code);
                allocator.free(item.command_key);
            }
            events.deinit(allocator);
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const inner_token = try reader.read();
            switch (inner_token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and
                        std.mem.eql(u8, child.local, "EventStruct") and
                        child.ns.len == 0)
                    {
                        const es = try decodeEventStruct(reader, allocator);
                        try events.append(allocator, es);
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

        if (events.items.len != len) return error.ArrayLengthMismatch;
        return .{ .events = events };
    }

    pub fn decodeInform(reader: *xml.Reader, allocator: std.mem.Allocator) !Inform {
        var device_id: ?cwmpModel.DeviceId = null;
        var event_list: ?cwmpModel.EventList = null;
        var max_envelopes: ?u32 = null;
        var current_time: ?[]const u8 = null;
        var retry_count: ?u32 = null;
        var parameter_list: ?cwmpModel.ParameterList = null;
        errdefer {
            if (device_id) |*d| d.deinit(allocator);
            if (event_list) |*e| e.deinit(allocator);
            if (current_time) |ct| allocator.free(ct);
            if (parameter_list) |*p| p.deinit(allocator);
        }

        while (true) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const elem = reader.elementNameNs();
                    if (elem.ns.len != 0) continue;
                    if (std.mem.eql(u8, elem.local, "DeviceId")) {
                        device_id = try decodeDeviceId(reader, allocator);
                    } else if (std.mem.eql(u8, elem.local, "Event")) {
                        event_list = try decodeEventList(reader, allocator);
                    } else if (std.mem.eql(u8, elem.local, "MaxEnvelopes")) {
                        const text = try reader.readElementText();
                        max_envelopes = try std.fmt.parseInt(u32, text, 10);
                    } else if (std.mem.eql(u8, elem.local, "CurrentTime")) {
                        current_time = try reader.readElementTextAlloc(allocator);
                    } else if (std.mem.eql(u8, elem.local, "RetryCount")) {
                        const text = try reader.readElementText();
                        retry_count = try std.fmt.parseInt(u32, text, 10);
                    } else if (std.mem.eql(u8, elem.local, "ParameterList")) {
                        parameter_list = try decodeParameterList(reader, allocator);
                    }
                },
                .element_end => {
                    if (device_id != null and event_list != null and max_envelopes != null and
                        current_time != null and retry_count != null and parameter_list != null)
                    {
                        return .{
                            .device_id = device_id.?,
                            .event_list = event_list.?,
                            .max_envelopes = max_envelopes.?,
                            .current_time = current_time.?,
                            .retry_count = retry_count.?,
                            .parameter_list = parameter_list.?,
                        };
                    }
                },
                .eof => return error.UnexpectedEof,
                else => {},
            }
        }

        return error.InvalidChildren;
    }

    pub fn decodeInformResponse(reader: *xml.Reader) !InformResponse {
        while (true) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const elem = reader.elementNameNs();
                    if (std.mem.eql(u8, elem.local, "MaxEnvelopes")) {
                        const text = try reader.readElementText();
                        const max_envelopes = try std.fmt.parseInt(u32, text, 10);
                        return .{ .max_envelopes = max_envelopes };
                    }
                },
                .eof => return error.UnexpectedEof,
                else => {},
            }
        }

        return error.InvalidChildren;
    }

    pub fn encodeInformResponse(writer: *xml.Writer, rpc: InformResponse) !void {
        try writer.elementStart("InformResponse");

        try writer.elementStart("MaxEnvelopes");
        var buf: [16]u8 = undefined;
        const val_str = std.fmt.bufPrint(&buf, "{d}", .{rpc.max_envelopes}) catch unreachable;
        try writer.text(val_str);
        try writer.elementEnd();

        try writer.elementEnd();
    }

    pub fn encodeGetParameterValues(writer: *xml.Writer, rpc: GetParameterValues) !void {
        try writer.elementStart("GetParameterValues");

        const len = rpc.parameter_names.items.len;
        var array_type_buf: [64]u8 = undefined;
        const array_type = std.fmt.bufPrint(&array_type_buf, "xsd:string[{d}]", .{len}) catch unreachable;

        try writer.elementStart("ParameterNames");
        try writer.attribute("soapenc:arrayType", array_type);

        for (rpc.parameter_names.items) |name| {
            try writer.elementStart("string");
            try writer.text(name);
            try writer.elementEnd();
        }

        try writer.elementEnd();

        try writer.elementEnd();
    }

    pub fn encodeAddObject(writer: *xml.Writer, rpc: AddObject) !void {
        try writer.elementStart("AddObject");

        try writer.elementStart("ObjectName");
        try writer.text(rpc.object_name);
        try writer.elementEnd();

        try writer.elementStart("ParameterKey");
        try writer.text(rpc.parameter_key);
        try writer.elementEnd();

        try writer.elementEnd();
    }

    pub fn encodeDeleteObject(writer: *xml.Writer, rpc: DeleteObject) !void {
        try writer.elementStart("DeleteObject");

        try writer.elementStart("ObjectName");
        try writer.text(rpc.object_name);
        try writer.elementEnd();

        try writer.elementStart("ParameterKey");
        try writer.text(rpc.parameter_key);
        try writer.elementEnd();

        try writer.elementEnd();
    }

    pub fn encodeSetParameterValues(writer: *xml.Writer, rpc: SetParameterValues) !void {
        try writer.elementStart("SetParameterValues");

        const len = rpc.parameter_list.parameters.items.len;
        var array_type_buf: [64]u8 = undefined;
        const array_type = std.fmt.bufPrint(&array_type_buf, "cwmp:ParameterValueStruct[{d}]", .{len}) catch unreachable;

        try writer.elementStart("ParameterList");
        try writer.attribute("soapenc:arrayType", array_type);

        for (rpc.parameter_list.parameters.items) |pvs| {
            try writer.elementStart("ParameterValueStruct");

            try writer.elementStart("Name");
            try writer.text(pvs.name);
            try writer.elementEnd();

            try writer.elementStart("Value");
            if (pvs.value.type) |t| {
                try writer.attribute("xsi:type", t);
            }
            try writer.text(pvs.value.content);
            try writer.elementEnd();

            try writer.elementEnd();
        }

        try writer.elementEnd();

        try writer.elementStart("ParameterKey");
        try writer.text(rpc.parameter_key);
        try writer.elementEnd();

        try writer.elementEnd();
    }

    fn parseBool(s: []const u8) !bool {
        if (std.mem.eql(u8, s, "1") or std.mem.eql(u8, s, "true")) return true;
        if (std.mem.eql(u8, s, "0") or std.mem.eql(u8, s, "false")) return false;
        return error.InvalidBoolValue;
    }

    fn boolStr(v: bool) []const u8 {
        return if (v) "1" else "0";
    }

    fn decodeStringArray(reader: *xml.Reader, allocator: std.mem.Allocator) !std.ArrayList([]const u8) {
        const idx = reader.attributeIndexNs(SOAP_ENCODING, "arrayType") orelse {
            return error.ExpectedAttributeArrayType;
        };
        const attr_value = try reader.attributeValue(idx);

        const len = parseArrayLength(attr_value) orelse {
            return error.InvalidArrayType;
        };

        var list = try std.ArrayList([]const u8).initCapacity(allocator, len);
        errdefer {
            for (list.items) |item| allocator.free(item);
            list.deinit(allocator);
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const inner_token = try reader.read();
            switch (inner_token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and
                        std.mem.eql(u8, child.local, "string") and
                        child.ns.len == 0)
                    {
                        const text = try reader.readElementTextAlloc(allocator);
                        try list.append(allocator, text);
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

        if (list.items.len != len) return error.ArrayLengthMismatch;
        return list;
    }

    pub fn decodeScheduleInform(reader: *xml.Reader, allocator: std.mem.Allocator) !ScheduleInform {
        var command_key: ?[]const u8 = null;
        var delay_seconds: ?u32 = null;
        errdefer {
            if (command_key) |ck| allocator.free(ck);
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and child.ns.len == 0) {
                        if (std.mem.eql(u8, child.local, "CommandKey")) {
                            command_key = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "DelaySeconds")) {
                            const text = try reader.readElementText();
                            delay_seconds = try std.fmt.parseInt(u32, text, 10);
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

        if (command_key == null) return error.MissingCommandKey;
        if (delay_seconds == null) return error.MissingDelaySeconds;

        return .{ .command_key = command_key.?, .delay_seconds = delay_seconds.? };
    }

    pub fn decodeScheduleInformResponse() !ScheduleInformResponse {
        return .{};
    }

    pub fn encodeGetParameterNames(writer: *xml.Writer, rpc: GetParameterNames) !void {
        try writer.elementStart("GetParameterNames");

        try writer.elementStart("ParameterPath");
        try writer.text(rpc.parameter_path);
        try writer.elementEnd();

        try writer.elementStart("NextLevel");
        try writer.text(boolStr(rpc.next_level));
        try writer.elementEnd();

        try writer.elementEnd();
    }

    pub fn decodeGetParameterNames(reader: *xml.Reader, allocator: std.mem.Allocator) !GetParameterNames {
        var parameter_path: ?[]const u8 = null;
        var next_level: ?bool = null;
        errdefer {
            if (parameter_path) |pp| allocator.free(pp);
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and child.ns.len == 0) {
                        if (std.mem.eql(u8, child.local, "ParameterPath")) {
                            parameter_path = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "NextLevel")) {
                            const text = try reader.readElementText();
                            next_level = try parseBool(text);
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

        if (parameter_path == null) return error.MissingParameterPath;
        if (next_level == null) return error.MissingNextLevel;

        return .{ .parameter_path = parameter_path.?, .next_level = next_level.? };
    }

    pub fn encodeScheduleInform(writer: *xml.Writer, rpc: ScheduleInform) !void {
        try writer.elementStart("ScheduleInform");

        try writer.elementStart("CommandKey");
        try writer.text(rpc.command_key);
        try writer.elementEnd();

        try writer.elementStart("DelaySeconds");
        var buf: [16]u8 = undefined;
        const val_str = std.fmt.bufPrint(&buf, "{d}", .{rpc.delay_seconds}) catch unreachable;
        try writer.text(val_str);
        try writer.elementEnd();

        try writer.elementEnd();
    }

    pub fn encodeSetParameterAttributes(writer: *xml.Writer, rpc: SetParameterAttributes) !void {
        try writer.elementStart("SetParameterAttributes");

        const len = rpc.parameter_list.items.len;
        var array_type_buf: [64]u8 = undefined;
        const array_type = std.fmt.bufPrint(&array_type_buf, "cwmp:SetParameterAttributesStruct[{d}]", .{len}) catch unreachable;

        try writer.elementStart("ParameterList");
        try writer.attribute("soapenc:arrayType", array_type);

        for (rpc.parameter_list.items) |spa| {
            try writer.elementStart("SetParameterAttributesStruct");

            try writer.elementStart("Name");
            try writer.text(spa.name);
            try writer.elementEnd();

            try writer.elementStart("NotificationChange");
            try writer.text(boolStr(spa.notification_change));
            try writer.elementEnd();

            try writer.elementStart("Notification");
            var notif_buf: [16]u8 = undefined;
            const notif_str = std.fmt.bufPrint(&notif_buf, "{d}", .{spa.notification}) catch unreachable;
            try writer.text(notif_str);
            try writer.elementEnd();

            try writer.elementStart("AccessListChange");
            try writer.text(boolStr(spa.access_list_change));
            try writer.elementEnd();

            const access_len = spa.access_list.items.len;
            var access_type_buf: [64]u8 = undefined;
            const access_type = std.fmt.bufPrint(&access_type_buf, "xsd:string[{d}]", .{access_len}) catch unreachable;

            try writer.elementStart("AccessList");
            try writer.attribute("soapenc:arrayType", access_type);
            for (spa.access_list.items) |item| {
                try writer.elementStart("string");
                try writer.text(item);
                try writer.elementEnd();
            }
            try writer.elementEnd();

            try writer.elementEnd();
        }

        try writer.elementEnd();

        try writer.elementStart("ParameterKey");
        try writer.text(rpc.parameter_key);
        try writer.elementEnd();

        try writer.elementEnd();
    }

    pub fn encodeGetParameterAttributes(writer: *xml.Writer, rpc: GetParameterAttributes) !void {
        try writer.elementStart("GetParameterAttributes");

        const len = rpc.parameter_names.items.len;
        var array_type_buf: [64]u8 = undefined;
        const array_type = std.fmt.bufPrint(&array_type_buf, "xsd:string[{d}]", .{len}) catch unreachable;

        try writer.elementStart("ParameterNames");
        try writer.attribute("soapenc:arrayType", array_type);

        for (rpc.parameter_names.items) |name| {
            try writer.elementStart("string");
            try writer.text(name);
            try writer.elementEnd();
        }

        try writer.elementEnd();

        try writer.elementEnd();
    }

    pub fn decodeGetParameterAttributes(reader: *xml.Reader, allocator: std.mem.Allocator) !GetParameterAttributes {
        while (true) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const elem = reader.elementNameNs();
                    if (std.mem.eql(u8, elem.local, "ParameterNames")) {
                        const parameter_names = try decodeStringArray(reader, allocator);
                        return .{ .parameter_names = parameter_names };
                    }
                },
                .eof => return error.UnexpectedEof,
                else => {},
            }
        }

        return error.InvalidChildren;
    }

    pub fn decodeSetParameterAttributesResponse(reader: *xml.Reader) !SetParameterAttributesResponse {
        while (true) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const elem = reader.elementNameNs();
                    if (std.mem.eql(u8, elem.local, "Status")) {
                        const text = try reader.readElementText();
                        const status = try std.fmt.parseInt(u32, text, 10);
                        return .{ .status = status };
                    }
                },
                .eof => return error.UnexpectedEof,
                else => {},
            }
        }

        return error.InvalidChildren;
    }

    pub fn decodeGetParameterNamesResponse(reader: *xml.Reader, allocator: std.mem.Allocator) !GetParameterNamesResponse {
        while (true) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const elem = reader.elementNameNs();
                    if (std.mem.eql(u8, elem.local, "ParameterList")) {
                        const parameter_list = try decodeParameterInfoList(reader, allocator);
                        return .{ .parameter_list = parameter_list };
                    }
                },
                .eof => return error.UnexpectedEof,
                else => {},
            }
        }

        return error.InvalidChildren;
    }

    pub fn decodeGetParameterAttributesResponse(reader: *xml.Reader, allocator: std.mem.Allocator) !GetParameterAttributesResponse {
        while (true) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const elem = reader.elementNameNs();
                    if (std.mem.eql(u8, elem.local, "ParameterList")) {
                        const parameter_list = try decodeParameterAttributeList(reader, allocator);
                        return .{ .parameter_list = parameter_list };
                    }
                },
                .eof => return error.UnexpectedEof,
                else => {},
            }
        }

        return error.InvalidChildren;
    }

    fn decodeSetParameterAttributesStruct(reader: *xml.Reader, allocator: std.mem.Allocator) !cwmpModel.SetParameterAttributesStruct {
        var name: ?[]const u8 = null;
        var notification_change: ?bool = null;
        var notification: ?u32 = null;
        var access_list_change: ?bool = null;
        var access_list: ?std.ArrayList([]const u8) = null;
        errdefer {
            if (name) |n| allocator.free(n);
            if (access_list) |*al| {
                for (al.items) |item| allocator.free(item);
                al.deinit(allocator);
            }
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and child.ns.len == 0) {
                        if (std.mem.eql(u8, child.local, "Name")) {
                            name = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "NotificationChange")) {
                            const text = try reader.readElementText();
                            notification_change = try parseBool(text);
                        } else if (std.mem.eql(u8, child.local, "Notification")) {
                            const text = try reader.readElementText();
                            notification = try std.fmt.parseInt(u32, text, 10);
                        } else if (std.mem.eql(u8, child.local, "AccessListChange")) {
                            const text = try reader.readElementText();
                            access_list_change = try parseBool(text);
                        } else if (std.mem.eql(u8, child.local, "AccessList")) {
                            access_list = try decodeStringArray(reader, allocator);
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

        if (name == null) return error.MissingName;
        if (notification_change == null) return error.MissingNotificationChange;
        if (notification == null) return error.MissingNotification;
        if (access_list_change == null) return error.MissingAccessListChange;
        if (access_list == null) return error.MissingAccessList;

        return .{
            .name = name.?,
            .notification_change = notification_change.?,
            .notification = notification.?,
            .access_list_change = access_list_change.?,
            .access_list = access_list.?,
        };
    }

    fn decodeSetParameterAttributesList(reader: *xml.Reader, allocator: std.mem.Allocator) !std.ArrayList(cwmpModel.SetParameterAttributesStruct) {
        const idx = reader.attributeIndexNs(SOAP_ENCODING, "arrayType") orelse {
            return error.ExpectedAttributeArrayType;
        };
        const attr_value = try reader.attributeValue(idx);

        const len = parseArrayLength(attr_value) orelse {
            return error.InvalidArrayType;
        };

        var list = try std.ArrayList(cwmpModel.SetParameterAttributesStruct).initCapacity(allocator, len);
        errdefer {
            for (list.items) |*item| item.deinit(allocator);
            list.deinit(allocator);
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const inner_token = try reader.read();
            switch (inner_token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and
                        std.mem.eql(u8, child.local, "SetParameterAttributesStruct") and
                        child.ns.len == 0)
                    {
                        const spa = try decodeSetParameterAttributesStruct(reader, allocator);
                        try list.append(allocator, spa);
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

        if (list.items.len != len) return error.ArrayLengthMismatch;
        return list;
    }

    pub fn decodeSetParameterAttributes(reader: *xml.Reader, allocator: std.mem.Allocator) !SetParameterAttributes {
        var parameter_list: ?std.ArrayList(cwmpModel.SetParameterAttributesStruct) = null;
        var parameter_key: ?[]const u8 = null;
        errdefer {
            if (parameter_list) |*pl| {
                for (pl.items) |*item| item.deinit(allocator);
                pl.deinit(allocator);
            }
            if (parameter_key) |pk| allocator.free(pk);
        }

        while (true) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const elem = reader.elementNameNs();
                    if (elem.ns.len != 0) continue;
                    if (std.mem.eql(u8, elem.local, "ParameterList")) {
                        parameter_list = try decodeSetParameterAttributesList(reader, allocator);
                    } else if (std.mem.eql(u8, elem.local, "ParameterKey")) {
                        parameter_key = try reader.readElementTextAlloc(allocator);
                    }
                },
                .element_end => {
                    if (parameter_list != null and parameter_key != null) {
                        return .{
                            .parameter_list = parameter_list.?,
                            .parameter_key = parameter_key.?,
                        };
                    }
                },
                .eof => return error.UnexpectedEof,
                else => {},
            }
        }

        return error.InvalidChildren;
    }

    fn decodeParameterInfoStruct(reader: *xml.Reader, allocator: std.mem.Allocator) !cwmpModel.ParameterInfoStruct {
        var name: ?[]const u8 = null;
        var writable: ?bool = null;
        errdefer {
            if (name) |n| allocator.free(n);
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and child.ns.len == 0) {
                        if (std.mem.eql(u8, child.local, "Name")) {
                            name = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "Writable")) {
                            const text = try reader.readElementText();
                            writable = try parseBool(text);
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

        if (name == null) return error.MissingName;
        if (writable == null) return error.MissingWritable;

        return .{ .name = name.?, .writable = writable.? };
    }

    fn decodeParameterInfoList(reader: *xml.Reader, allocator: std.mem.Allocator) !std.ArrayList(cwmpModel.ParameterInfoStruct) {
        const idx = reader.attributeIndexNs(SOAP_ENCODING, "arrayType") orelse {
            return error.ExpectedAttributeArrayType;
        };
        const attr_value = try reader.attributeValue(idx);

        const len = parseArrayLength(attr_value) orelse {
            return error.InvalidArrayType;
        };

        var list = try std.ArrayList(cwmpModel.ParameterInfoStruct).initCapacity(allocator, len);
        errdefer {
            for (list.items) |*item| item.deinit(allocator);
            list.deinit(allocator);
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const inner_token = try reader.read();
            switch (inner_token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and
                        std.mem.eql(u8, child.local, "ParameterInfoStruct") and
                        child.ns.len == 0)
                    {
                        const pis = try decodeParameterInfoStruct(reader, allocator);
                        try list.append(allocator, pis);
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

        if (list.items.len != len) return error.ArrayLengthMismatch;
        return list;
    }

    pub fn encodeGetParameterNamesResponse(writer: *xml.Writer, rpc: GetParameterNamesResponse) !void {
        try writer.elementStart("GetParameterNamesResponse");

        const len = rpc.parameter_list.items.len;
        var array_type_buf: [64]u8 = undefined;
        const array_type = std.fmt.bufPrint(&array_type_buf, "cwmp:ParameterInfoStruct[{d}]", .{len}) catch unreachable;

        try writer.elementStart("ParameterList");
        try writer.attribute("soapenc:arrayType", array_type);

        for (rpc.parameter_list.items) |pis| {
            try writer.elementStart("ParameterInfoStruct");

            try writer.elementStart("Name");
            try writer.text(pis.name);
            try writer.elementEnd();

            try writer.elementStart("Writable");
            try writer.text(boolStr(pis.writable));
            try writer.elementEnd();

            try writer.elementEnd();
        }

        try writer.elementEnd();

        try writer.elementEnd();
    }

    fn decodeParameterAttributeStruct(reader: *xml.Reader, allocator: std.mem.Allocator) !cwmpModel.ParameterAttributeStruct {
        var name: ?[]const u8 = null;
        var notification: ?u32 = null;
        var access_list: ?std.ArrayList([]const u8) = null;
        errdefer {
            if (name) |n| allocator.free(n);
            if (access_list) |*al| {
                for (al.items) |item| allocator.free(item);
                al.deinit(allocator);
            }
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and child.ns.len == 0) {
                        if (std.mem.eql(u8, child.local, "Name")) {
                            name = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "Notification")) {
                            const text = try reader.readElementText();
                            notification = try std.fmt.parseInt(u32, text, 10);
                        } else if (std.mem.eql(u8, child.local, "AccessList")) {
                            access_list = try decodeStringArray(reader, allocator);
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

        if (name == null) return error.MissingName;
        if (notification == null) return error.MissingNotification;
        if (access_list == null) return error.MissingAccessList;

        return .{
            .name = name.?,
            .notification = notification.?,
            .access_list = access_list.?,
        };
    }

    fn decodeParameterAttributeList(reader: *xml.Reader, allocator: std.mem.Allocator) !std.ArrayList(cwmpModel.ParameterAttributeStruct) {
        const idx = reader.attributeIndexNs(SOAP_ENCODING, "arrayType") orelse {
            return error.ExpectedAttributeArrayType;
        };
        const attr_value = try reader.attributeValue(idx);

        const len = parseArrayLength(attr_value) orelse {
            return error.InvalidArrayType;
        };

        var list = try std.ArrayList(cwmpModel.ParameterAttributeStruct).initCapacity(allocator, len);
        errdefer {
            for (list.items) |*item| item.deinit(allocator);
            list.deinit(allocator);
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const inner_token = try reader.read();
            switch (inner_token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and
                        std.mem.eql(u8, child.local, "ParameterAttributeStruct") and
                        child.ns.len == 0)
                    {
                        const pas = try decodeParameterAttributeStruct(reader, allocator);
                        try list.append(allocator, pas);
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

        if (list.items.len != len) return error.ArrayLengthMismatch;
        return list;
    }

    pub fn encodeGetParameterAttributesResponse(writer: *xml.Writer, rpc: GetParameterAttributesResponse) !void {
        try writer.elementStart("GetParameterAttributesResponse");

        const len = rpc.parameter_list.items.len;
        var array_type_buf: [64]u8 = undefined;
        const array_type = std.fmt.bufPrint(&array_type_buf, "cwmp:ParameterAttributeStruct[{d}]", .{len}) catch unreachable;

        try writer.elementStart("ParameterList");
        try writer.attribute("soapenc:arrayType", array_type);

        for (rpc.parameter_list.items) |pas| {
            try writer.elementStart("ParameterAttributeStruct");

            try writer.elementStart("Name");
            try writer.text(pas.name);
            try writer.elementEnd();

            try writer.elementStart("Notification");
            var notif_buf: [16]u8 = undefined;
            const notif_str = std.fmt.bufPrint(&notif_buf, "{d}", .{pas.notification}) catch unreachable;
            try writer.text(notif_str);
            try writer.elementEnd();

            const access_len = pas.access_list.items.len;
            var access_type_buf: [64]u8 = undefined;
            const access_type = std.fmt.bufPrint(&access_type_buf, "xsd:string[{d}]", .{access_len}) catch unreachable;

            try writer.elementStart("AccessList");
            try writer.attribute("soapenc:arrayType", access_type);
            for (pas.access_list.items) |item| {
                try writer.elementStart("string");
                try writer.text(item);
                try writer.elementEnd();
            }
            try writer.elementEnd();

            try writer.elementEnd();
        }

        try writer.elementEnd();

        try writer.elementEnd();
    }

    pub fn encodeDownload(writer: *xml.Writer, rpc: Download) !void {
        try writer.elementStart("Download");

        try writer.elementStart("CommandKey");
        try writer.text(rpc.command_key);
        try writer.elementEnd();

        try writer.elementStart("FileType");
        try writer.text(rpc.file_type);
        try writer.elementEnd();

        try writer.elementStart("URL");
        try writer.text(rpc.url);
        try writer.elementEnd();

        try writer.elementStart("Username");
        try writer.text(rpc.username);
        try writer.elementEnd();

        try writer.elementStart("Password");
        try writer.text(rpc.password);
        try writer.elementEnd();

        try writer.elementStart("FileSize");
        var size_buf: [16]u8 = undefined;
        const size_str = std.fmt.bufPrint(&size_buf, "{d}", .{rpc.file_size}) catch unreachable;
        try writer.text(size_str);
        try writer.elementEnd();

        try writer.elementStart("TargetFileName");
        try writer.text(rpc.target_file_name);
        try writer.elementEnd();

        try writer.elementStart("DelaySeconds");
        var delay_buf: [16]u8 = undefined;
        const delay_str = std.fmt.bufPrint(&delay_buf, "{d}", .{rpc.delay_seconds}) catch unreachable;
        try writer.text(delay_str);
        try writer.elementEnd();

        try writer.elementStart("SuccessURL");
        try writer.text(rpc.success_url);
        try writer.elementEnd();

        try writer.elementStart("FailureURL");
        try writer.text(rpc.failure_url);
        try writer.elementEnd();

        try writer.elementEnd();
    }

    pub fn decodeDownload(reader: *xml.Reader, allocator: std.mem.Allocator) !Download {
        var command_key: ?[]const u8 = null;
        var file_type: ?[]const u8 = null;
        var url: ?[]const u8 = null;
        var username: ?[]const u8 = null;
        var password: ?[]const u8 = null;
        var file_size: ?u32 = null;
        var target_file_name: ?[]const u8 = null;
        var delay_seconds: ?u32 = null;
        var success_url: ?[]const u8 = null;
        var failure_url: ?[]const u8 = null;
        errdefer {
            if (command_key) |v| allocator.free(v);
            if (file_type) |v| allocator.free(v);
            if (url) |v| allocator.free(v);
            if (username) |v| allocator.free(v);
            if (password) |v| allocator.free(v);
            if (target_file_name) |v| allocator.free(v);
            if (success_url) |v| allocator.free(v);
            if (failure_url) |v| allocator.free(v);
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and child.ns.len == 0) {
                        if (std.mem.eql(u8, child.local, "CommandKey")) {
                            command_key = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "FileType")) {
                            file_type = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "URL")) {
                            url = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "Username")) {
                            username = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "Password")) {
                            password = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "FileSize")) {
                            const text = try reader.readElementText();
                            file_size = try std.fmt.parseInt(u32, text, 10);
                        } else if (std.mem.eql(u8, child.local, "TargetFileName")) {
                            target_file_name = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "DelaySeconds")) {
                            const text = try reader.readElementText();
                            delay_seconds = try std.fmt.parseInt(u32, text, 10);
                        } else if (std.mem.eql(u8, child.local, "SuccessURL")) {
                            success_url = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "FailureURL")) {
                            failure_url = try reader.readElementTextAlloc(allocator);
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

        if (command_key == null) return error.MissingCommandKey;
        if (file_type == null) return error.MissingFileType;
        if (url == null) return error.MissingUrl;
        if (username == null) return error.MissingUsername;
        if (password == null) return error.MissingPassword;
        if (file_size == null) return error.MissingFileSize;
        if (target_file_name == null) return error.MissingTargetFileName;
        if (delay_seconds == null) return error.MissingDelaySeconds;
        if (success_url == null) return error.MissingSuccessUrl;
        if (failure_url == null) return error.MissingFailureUrl;

        return .{
            .command_key = command_key.?,
            .file_type = file_type.?,
            .url = url.?,
            .username = username.?,
            .password = password.?,
            .file_size = file_size.?,
            .target_file_name = target_file_name.?,
            .delay_seconds = delay_seconds.?,
            .success_url = success_url.?,
            .failure_url = failure_url.?,
        };
    }

    pub fn decodeDownloadResponse(reader: *xml.Reader, allocator: std.mem.Allocator) !DownloadResponse {
        var status: ?u32 = null;
        var start_time: ?[]const u8 = null;
        var complete_time: ?[]const u8 = null;
        errdefer {
            if (start_time) |v| allocator.free(v);
            if (complete_time) |v| allocator.free(v);
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and child.ns.len == 0) {
                        if (std.mem.eql(u8, child.local, "Status")) {
                            const text = try reader.readElementText();
                            status = try std.fmt.parseInt(u32, text, 10);
                        } else if (std.mem.eql(u8, child.local, "StartTime")) {
                            start_time = try reader.readElementTextAlloc(allocator);
                        } else if (std.mem.eql(u8, child.local, "CompleteTime")) {
                            complete_time = try reader.readElementTextAlloc(allocator);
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

        if (status == null) return error.MissingStatus;
        if (start_time == null) return error.MissingStartTime;
        if (complete_time == null) return error.MissingCompleteTime;

        return .{
            .status = status.?,
            .start_time = start_time.?,
            .complete_time = complete_time.?,
        };
    }

    fn parseArrayLength(attr_value: []const u8) ?usize {
        const start = std.mem.indexOf(u8, attr_value, "[") orelse return null;
        const end = std.mem.indexOfPos(u8, attr_value, start + 1, "]") orelse return null;
        const num_str = attr_value[start + 1 .. end];
        return std.fmt.parseInt(usize, num_str, 10) catch null;
    }
};

pub const cwmpFault = struct {
    pub const Fault = struct {
        fault_code: u32,
        fault_string: []const u8,

        pub fn deinit(self: *Fault, allocator: std.mem.Allocator) void {
            allocator.free(self.fault_string);
        }
    };

    pub fn decodeFault(reader: *xml.Reader, allocator: std.mem.Allocator) !Fault {
        var fault_code: ?u32 = null;
        var fault_string: ?[]const u8 = null;
        errdefer {
            if (fault_string) |fs| allocator.free(fs);
        }

        var depth: u32 = 1;
        while (depth > 0) {
            const token = try reader.read();
            switch (token) {
                .element_start => {
                    const child = reader.elementNameNs();
                    if (depth == 1 and child.ns.len == 0) {
                        if (std.mem.eql(u8, child.local, "FaultCode")) {
                            const text = try reader.readElementText();
                            fault_code = try std.fmt.parseInt(u32, text, 10);
                        } else if (std.mem.eql(u8, child.local, "FaultString")) {
                            fault_string = try reader.readElementTextAlloc(allocator);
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

        if (fault_code == null) return error.MissingFaultCode;
        if (fault_string == null) return error.MissingFaultString;

        return .{ .fault_code = fault_code.?, .fault_string = fault_string.? };
    }

    pub fn encodeFault(writer: *xml.Writer, fault: Fault) !void {
        try writer.elementStart("cwmp:Fault");

        try writer.elementStart("FaultCode");
        var buf: [16]u8 = undefined;
        const val_str = std.fmt.bufPrint(&buf, "{d}", .{fault.fault_code}) catch unreachable;
        try writer.text(val_str);
        try writer.elementEnd();

        try writer.elementStart("FaultString");
        try writer.text(fault.fault_string);
        try writer.elementEnd();

        try writer.elementEnd();
    }
};
