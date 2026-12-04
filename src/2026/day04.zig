const std = @import("std");

const data = @embedFile("data/day04.txt");

// The printer repeats the instruction list P (length k) until the barcode
// length n is reached, so position i of the output shows P[i mod k]. The
// barcode matches iff every known color agrees with P, i.e. iff each residue
// class mod k contains at most one distinct known color ('?' is free).
fn feasibleK(barcode: []const u8, k: usize) bool {
    for (0..k) |r| {
        var known: u8 = 0;
        var i = r;
        while (i < barcode.len) : (i += k) {
            const c = barcode[i];
            if (c == '?') continue;
            if (known == 0) {
                known = c;
            } else if (known != c) return false;
        }
    }
    return true;
}

fn minInstructions(barcode: []const u8) u32 {
    var k: usize = 1;
    while (k <= barcode.len) : (k += 1) {
        if (feasibleK(barcode, k)) return @intCast(k);
    }
    unreachable; // k = n is always feasible
}

fn joinBarcodes(text: []const u8, out: []u8) usize {
    var n: usize = 0;
    for (text) |c| {
        if (c == '\n' or c == '\r') continue;
        out[n] = c;
        n += 1;
    }
    return n;
}

fn totalInstructions(text: []const u8) u64 {
    var total: u64 = 0;
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |line| {
        const l = std.mem.trim(u8, line, "\r");
        if (l.len == 0) continue;
        total += minInstructions(l);
    }
    return total;
}

pub fn main() !void {
    var barcodes: usize = 0;
    var it = std.mem.splitScalar(u8, data, '\n');
    while (it.next()) |line| {
        if (std.mem.trim(u8, line, "\r").len > 0) barcodes += 1;
    }
    print("part 1: {d}\n", .{totalInstructions(data)});

    // Part 2: the whole document is one giant barcode with stray newlines.
    var joined: [data.len]u8 = undefined;
    const n = joinBarcodes(data, &joined);
    print("part 2: {d}\n", .{minInstructions(joined[0..n])});
    print("input: {d} barcodes, joined length {d}\n", .{ barcodes, n });
}

test "day 4 examples" {
    const cases = [_]struct { barcode: []const u8, want: u32 }{
        .{ .barcode = "rgbrgbrgbr", .want = 3 }, // rgb
        .{ .barcode = "?rv", .want = 2 }, // vr
        .{ .barcode = "o??v???y", .want = 5 }, // ovyvo
        .{ .barcode = "??bg?v??", .want = 4 }, // bvbg
        .{ .barcode = "??b?????", .want = 1 }, // b
        .{ .barcode = "???", .want = 1 }, // r
        .{ .barcode = "rgbrgbrg", .want = 3 },
        .{ .barcode = "rv", .want = 2 },
        .{ .barcode = "vvvv", .want = 1 },
    };
    for (cases) |c| {
        try std.testing.expectEqual(c.want, minInstructions(c.barcode));
    }
    try std.testing.expectEqual(
        16,
        totalInstructions("rgbrgbrgbr\n?rv\no??v???y\n??bg?v??\n??b?????\n???\n"),
    );
}

test "day 4 part 2 example" {
    const doc = "rro??\n?g\n?g???\n??r?????\n??g?\n??\nyy?v?o\n???v\nb?g??\n?y??v?or\n????r?o\n??\n?????\n?r??v?r\n";
    var joined: [128]u8 = undefined;
    const n = joinBarcodes(doc, &joined);
    try std.testing.expectEqual(@as(usize, 70), n);
    try std.testing.expectEqualStrings(
        "rro???g?g?????r???????g???yy?v?o???vb?g???y??v?or????r?o????????r??v?r",
        joined[0..n],
    );
    try std.testing.expectEqual(@as(u32, 16), minInstructions(joined[0..n]));
}

// Useful stdlib functions
const print = std.debug.print;

// Generated from template/template.zig.
// Run `zig build generate` to update.
// Only unmodified days will be updated.
