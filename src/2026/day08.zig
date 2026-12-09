const std = @import("std");

const data = @embedFile("data/day08.txt");

const Params = struct { seed: []const u8, start: u64, len: u64 };

fn parseInt(s: []const u8) u64 {
    return std.fmt.parseInt(u64, s, 10) catch unreachable;
}

fn parseInput(text: []const u8) Params {
    var p: Params = undefined;
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |line_raw| {
        const line = std.mem.trim(u8, line_raw, "\r ");
        if (std.mem.startsWith(u8, line, "Seed: ")) {
            p.seed = std.mem.trim(u8, line[6..], " ");
        } else if (std.mem.startsWith(u8, line, "Password start: ")) {
            p.start = parseInt(std.mem.trim(u8, line[16..], " "));
        } else if (std.mem.startsWith(u8, line, "Password length: ")) {
            p.len = parseInt(std.mem.trim(u8, line[17..], " "));
        }
    }
    return p;
}

// Step N (1-based) copies the N letters starting at the Nth letter
// (0-based slice [N-1, 2N-1)) reversed onto the end. The string keeps the
// seed as a prefix forever, and every step's source is inside the prefix
// grown so far, so plain simulation is exact.
fn extendTo(seed: []const u8, need: usize, buf: []u8) usize {
    var len = seed.len;
    @memcpy(buf[0..len], seed);
    var step: usize = 1;
    while (len < need) : (step += 1) {
        if (2 * step - 1 > len) unreachable; // source beyond current string
        if (len + step > buf.len) unreachable; // buffer sizing invariant
        for (0..step) |i| {
            buf[len + i] = buf[2 * step - 2 - i];
        }
        len += step;
    }
    return len;
}

fn password(text: []const u8, buf: []u8) []const u8 {
    const p = parseInput(text);
    const need: usize = @intCast(p.start - 1 + p.len);
    _ = extendTo(p.seed, need, buf);
    return buf[@intCast(p.start - 1)..need];
}

fn isqrt64(v: u64) u64 {
    var r: u64 = @intFromFloat(@sqrt(@as(f64, @floatFromInt(v))));
    while (r > 0 and r * r > v) r -= 1;
    while ((r + 1) * (r + 1) <= v) r += 1;
    return r;
}

// Character at position `i` of the extended string, without materializing
// it. Position i falls in step N's appended block (s0 + (N-1)N/2 <= i <
// s0 + N(N+1)/2) and was copied reversed from position 2N-2-j where j is the
// offset in the block. The source sits at ~2*sqrt(2i), so walking backwards
// reaches the seed in ~log log i hops (s_{N-1} > 2N-2 always holds here, so
// every hop strictly decreases the position).
fn charAt(seed: []const u8, i: u64) u8 {
    const s0 = seed.len;
    var pos = i;
    while (pos >= s0) {
        const m = pos - s0;
        const twice = 2 * m;
        const r = isqrt64(1 + 8 * m);
        var n: u64 = if (r >= 1) (r - 1) / 2 else 0;
        while (n * (n + 1) <= twice) n += 1;
        while (n > 1 and (n - 1) * n > twice) n -= 1;
        const s_prev = s0 + (n - 1) * n / 2;
        const j = pos - s_prev;
        pos = 2 * n - 2 - j;
    }
    return seed[@intCast(pos)];
}

fn passwordAt(seed: []const u8, start: u64, len: usize, out: []u8) void {
    for (0..len) |k| {
        out[k] = charAt(seed, start - 1 + k);
    }
}

pub fn main() !void {
    const p = parseInput(data);
    var buf: [1 << 16]u8 = undefined;
    const pw = password(data, &buf);
    print("part 1: {s}\n", .{pw});
    var pw2: [64]u8 = undefined;
    if (p.len > pw2.len) unreachable;
    const start2 = p.start + 100_000_000_000_000;
    passwordAt(p.seed, start2, @intCast(p.len), &pw2);
    print("part 2: {s}\n", .{pw2[0..@intCast(p.len)]});
    print("input: seed {s}, start {d}, length {d}\n", .{ p.seed, p.start, p.len });
}

test "day 8 example" {
    const example = "Seed: abcde\nPassword start: 60\nPassword length: 8\n";
    var buf: [256]u8 = undefined;
    try std.testing.expectEqualStrings("dceacbed", password(example, &buf));
}

test "day 8 step traces" {
    const expect = [_][]const u8{
        "abcdea",
        "abcdeacb",
        "abcdeacbedc",
        "abcdeacbedccaed",
        "abcdeacbedccaedebcae",
        "abcdeacbedccaedebcaecdebca",
        "abcdeacbedccaedebcaecdebcaaccdebc",
    };
    var buf: [256]u8 = undefined;
    const seed = "abcde";
    var len = extendTo(seed, expect[0].len, &buf);
    for (expect) |want| {
        try std.testing.expectEqualStrings(want, buf[0..len]);
        len = extendTo(seed, len + 1, &buf);
    }
}

test "day 8 backward walk matches simulation" {
    var buf: [1 << 16]u8 = undefined;
    for ([_][]const u8{ "abcde", "hqrnpjkg" }) |seed| {
        const need: usize = 2000;
        const len = extendTo(seed, need, &buf);
        for (0..len) |i| {
            try std.testing.expectEqual(buf[i], charAt(seed, @intCast(i)));
        }
    }
    // part 2 example: 8 letters starting at the 100000000000060th letter
    var out: [8]u8 = undefined;
    passwordAt("abcde", 100_000_000_000_060, 8, &out);
    try std.testing.expectEqualStrings("edebcaac", &out);
}

// Useful stdlib functions
const print = std.debug.print;

// Generated from template/template.zig.
// Run `zig build generate` to update.
// Only unmodified days will be updated.
