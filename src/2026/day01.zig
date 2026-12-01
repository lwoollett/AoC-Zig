const std = @import("std");

const data = @embedFile("data/day01.txt");

// IDs are 100..999 (see day01.txt), so a dense count table suffices.
const MAX_ID = 1000;

const Entry = struct { id: u32, n: u32 };

fn byCountDesc(_: void, a: Entry, b: Entry) bool {
    if (a.n != b.n) return a.n > b.n;
    return a.id > b.id;
}

pub fn main() !void {
    var counts: [MAX_ID]u32 = @splat(0);

    var lines = tokenizeAny(u8, data, "\n");
    while (lines.next()) |line| {
        const id = try parseInt(u32, line, 10);
        counts[id] += 1;
    }

    var entries: [MAX_ID]Entry = undefined;
    var n_entries: usize = 0;
    for (counts, 0..) |n, id| {
        if (n == 0) continue;
        entries[n_entries] = .{ .id = @intCast(id), .n = n };
        n_entries += 1;
    }
    std.mem.sort(Entry, entries[0..n_entries], {}, byCountDesc);

    const part1: u64 = @as(u64, entries[0].id) * entries[1].id * entries[2].id;
    print("part 1: {d}\n", .{part1});
    print("top 3: {d} (x{d}), {d} (x{d}), {d} (x{d})\n", .{
        entries[0].id, entries[0].n, entries[1].id, entries[1].n, entries[2].id, entries[2].n,
    });

    // part 2: three least common — the count-1 and count-2 tail is
    // unambiguous (next tier is 3), so the last three of the sorted list are it
    const l1 = entries[n_entries - 1];
    const l2 = entries[n_entries - 2];
    const l3 = entries[n_entries - 3];
    const part2: u64 = @as(u64, l1.id) * l2.id * l3.id;
    print("part 2: {d}\n", .{part2});
    print("bottom 3: {d} (x{d}), {d} (x{d}), {d} (x{d})\n", .{ l1.id, l1.n, l2.id, l2.n, l3.id, l3.n });
}

// Useful stdlib functions
const tokenizeAny = std.mem.tokenizeAny;
const parseInt = std.fmt.parseInt;
const print = std.debug.print;

// Generated from template/template.zig.
// Run `zig build generate` to update.
// Only unmodified days will be updated.
