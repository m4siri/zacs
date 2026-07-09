const std = @import("std");
const parser = @import("parser");

const Script = struct { name: []const u8, priority: i32, path: []const u8, @"pre-condition": []const u8, condition: []const u8 };

pub const Config = struct { scripts: []const Script };
