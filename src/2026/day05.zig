const std = @import("std");

const data = @embedFile("data/day05.txt");

const Op = union(enum) {
    append: u64, // [A]: append A's digits (replace if value is 0)
    mul: u64, // [*A]
    div: u64, // [/A] floor
    subst: struct { from: u8, to: u8 }, // [A->B] digit rewrite
    oct, // [oct]: value -> digits of its octal form, read as decimal
    bksp, // [bksp]: drop rightmost decimal digit
};

const MAX_BUTTONS = 16;
const MAX_VALUES = 8192;

fn parseNum(s: []const u8) u64 {
    return std.fmt.parseInt(u64, s, 10) catch unreachable;
}

fn parseButtons(text: []const u8, ops: *[MAX_BUTTONS]Op) usize {
    var n: usize = 0;
    var it = std.mem.tokenizeAny(u8, text, " \t\r\n");
    while (it.next()) |tok| {
        const inner = std.mem.trim(u8, tok, "[]");
        if (std.mem.eql(u8, inner, "oct")) {
            ops[n] = .oct;
        } else if (std.mem.eql(u8, inner, "bksp")) {
            ops[n] = .bksp;
        } else if (inner[0] == '*') {
            ops[n] = .{ .mul = parseNum(inner[1..]) };
        } else if (inner[0] == '/') {
            ops[n] = .{ .div = parseNum(inner[1..]) };
        } else if (std.mem.indexOf(u8, inner, "->")) |arrow| {
            ops[n] = .{ .subst = .{ .from = inner[0], .to = inner[arrow + 2] } };
        } else {
            ops[n] = .{ .append = parseNum(inner) };
        }
        n += 1;
    }
    return n;
}

// Render v's digits in `base` ("0" for zero, no leading zeros otherwise).
fn renderBase(v: u64, base: u64, buf: []u8) []u8 {
    var tmp: [24]u8 = undefined;
    var i: usize = 0;
    var x = v;
    while (true) {
        tmp[i] = @intCast('0' + @rem(x, base));
        i += 1;
        x = @divTrunc(x, base);
        if (x == 0) break;
    }
    for (0..i) |j| buf[j] = tmp[i - 1 - j];
    return buf[0..i];
}

fn parseDec(s: []const u8) u64 {
    var v: u64 = 0;
    for (s) |c| v = v * 10 + (c - '0');
    return v;
}

fn apply(op: Op, v: u64) u64 {
    return switch (op) {
        .append => |a| if (v == 0) a else blk: {
            var buf: [24]u8 = undefined;
            const ds = renderBase(a, 10, &buf);
            var m: u64 = 1;
            for (ds) |_| m *= 10;
            break :blk v * m + a;
        },
        .mul => |a| v * a,
        .div => |a| @divTrunc(v, a),
        .subst => |s| blk: {
            var buf: [24]u8 = undefined;
            const ds = renderBase(v, 10, &buf);
            for (ds) |*c| {
                if (c.* == s.from) c.* = s.to;
            }
            break :blk parseDec(ds);
        },
        .oct => blk: {
            var buf: [24]u8 = undefined;
            break :blk parseDec(renderBase(v, 8, &buf));
        },
        .bksp => @divTrunc(v, 10),
    };
}

// All values reachable in at most `presses` button presses from 0, sorted
// ascending, written to out; returns the count.
fn reachable(ops: []const Op, presses: usize, out: *[MAX_VALUES]u64) usize {
    var layer: [MAX_VALUES]u64 = undefined;
    var next: [MAX_VALUES]u64 = undefined;
    var nout: usize = 1;
    var nl: usize = 1;
    layer[0] = 0;
    out[0] = 0;
    for (1..presses + 1) |_| {
        var nn: usize = 0;
        for (layer[0..nl]) |v| {
            for (ops) |op| {
                next[nn] = apply(op, v);
                nn += 1;
            }
        }
        std.mem.sort(u64, next[0..nn], {}, std.sort.asc(u64));
        var ul: usize = 0;
        for (next[0..nn], 0..) |val, i| {
            if (i == 0 or val != next[i - 1]) {
                next[ul] = val;
                ul += 1;
            }
        }
        @memcpy(layer[0..ul], next[0..ul]);
        nl = ul;
        @memcpy(out[nout..][0..ul], next[0..ul]);
        nout += ul;
    }
    std.mem.sort(u64, out[0..nout], {}, std.sort.asc(u64));
    var u: usize = 0;
    for (out[0..nout], 0..) |val, i| {
        if (i == 0 or val != out[i - 1]) {
            out[u] = val;
            u += 1;
        }
    }
    return u;
}

fn sumReachable(ops: []const Op, presses: usize) u64 {
    var vals: [MAX_VALUES]u64 = undefined;
    const n = reachable(ops, presses, &vals);
    var total: u64 = 0;
    for (vals[0..n]) |v| total += v;
    return total;
}

// Part 2: unlimited presses, but a press whose result would need more than
// four digits does nothing, so the state space is values 0..9999 and the
// reachable set is the closure of 0 under the buttons.
fn sumReachableUnbounded(ops: []const Op) u64 {
    const CAP: u64 = 9999;
    var seen: [CAP + 1]bool = @splat(false);
    var stack: [CAP + 1]u32 = undefined;
    var top: usize = 0;
    stack[top] = 0;
    top += 1;
    seen[0] = true;
    var total: u64 = 0;
    while (top > 0) {
        top -= 1;
        const v: u64 = stack[top];
        total += v;
        for (ops) |op| {
            const w = apply(op, v);
            if (w > CAP) continue; // button does nothing; v already counted
            if (!seen[@intCast(w)]) {
                seen[@intCast(w)] = true;
                stack[top] = @intCast(w);
                top += 1;
            }
        }
    }
    return total;
}

pub fn main() !void {
    var ops: [MAX_BUTTONS]Op = undefined;
    const nops = parseButtons(data, &ops);
    print("part 1: {d}\n", .{sumReachable(ops[0..nops], 3)});
    print("part 2: {d}\n", .{sumReachableUnbounded(ops[0..nops])});
    print("input: {d} buttons\n", .{nops});
}

test "day 5 op semantics" {
    var buf: [24]u8 = undefined;
    try std.testing.expectEqualStrings("173", renderBase(123, 8, &buf));
    try std.testing.expectEqualStrings("0", renderBase(0, 8, &buf));
    try std.testing.expectEqual(@as(u64, 173), apply(.oct, 123));
    try std.testing.expectEqual(@as(u64, 255), apply(.oct, 173));
    try std.testing.expectEqual(@as(u64, 33), apply(.{ .append = 3 }, 3));
    try std.testing.expectEqual(@as(u64, 3), apply(.{ .append = 3 }, 0));
    try std.testing.expectEqual(@as(u64, 1353), apply(.{ .mul = 11 }, 123));
    try std.testing.expectEqual(@as(u64, 0), apply(.{ .mul = 11 }, 0));
    try std.testing.expectEqual(@as(u64, 16), apply(.{ .div = 7 }, 118));
    try std.testing.expectEqual(@as(u64, 2), apply(.{ .div = 7 }, 16));
    try std.testing.expectEqual(@as(u64, 808), apply(.{ .subst = .{ .from = '1', .to = '8' } }, 101));
    try std.testing.expectEqual(@as(u64, 8), apply(.{ .subst = .{ .from = '0', .to = '8' } }, 0));
    try std.testing.expectEqual(@as(u64, 2), apply(.bksp, 26));
    try std.testing.expectEqual(@as(u64, 0), apply(.bksp, 2));
    try std.testing.expectEqual(@as(u64, 0), apply(.bksp, 0));
}

test "day 5 example" {
    const text = "[9] [*9] [/2] [1->9] [oct] [bksp]";
    var ops: [MAX_BUTTONS]Op = undefined;
    const nops = parseButtons(text, &ops);
    try std.testing.expectEqual(@as(usize, 6), nops);

    var vals: [MAX_VALUES]u64 = undefined;
    const n = reachable(ops[0..nops], 3, &vals);
    const want = [_]u64{
        0,   1,   2,   4,   5,   8,   9,   11,  13,  36,
        40,  49,  81,  89,  99,  119, 121, 143, 729, 819,
        891, 999,
    };
    try std.testing.expectEqual(want.len, n);
    try std.testing.expectEqualSlices(u64, &want, vals[0..n]);
    try std.testing.expectEqual(@as(u64, 4268), sumReachable(ops[0..nops], 3));
    try std.testing.expectEqual(@as(u64, 35332647), sumReachableUnbounded(ops[0..nops]));
}

test "day 5 four-digit cap semantics" {
    // [*2] works up to 8192, then the result 16384 exceeds four digits and
    // the press does nothing.
    try std.testing.expectEqual(@as(u64, 8192), apply(.{ .mul = 2 }, 4096));
    try std.testing.expectEqual(@as(u64, 16384), apply(.{ .mul = 2 }, 8192)); // caller treats >9999 as no-op
}

// Useful stdlib functions
const print = std.debug.print;

// Generated from template/template.zig.
// Run `zig build generate` to update.
// Only unmodified days will be updated.
