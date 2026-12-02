const std = @import("std");

const data = @embedFile("data/day02.txt");

// Waypoints cycle r,o,y,g,b,v (indices 0..5). The robot starts at a red
// waypoint (position 0). Each instruction char is a color: travel to the next
// waypoint of that color. The total distance equals the final position, so
// simulating positions is all that's needed.
fn run(program: []const u8) u64 {
    var p: u64 = 0;
    for (program) |c| {
        const i: u6 = @intCast(p % 6);
        p += stepLen(colorIdx(c), i);
    }
    return p;
}

// Part 2: rearrange the program so each instruction is the one that travels
// the furthest from the current position. From a waypoint of color i the
// colors in decreasing distance are i (6), i-1 (5), ..., i-5 (1) mod 6 — all
// distances are distinct, so the first stocked color in that order is the pick.
fn runGreedy(program: []const u8) u64 {
    var counts: [6]u32 = @splat(0);
    for (program) |c| counts[colorIdx(c)] += 1;

    var p: u64 = 0;
    var left: usize = program.len;
    while (left > 0) : (left -= 1) {
        const i: u6 = @intCast(p % 6);
        for (prefer[i]) |c| {
            if (counts[c] == 0) continue;
            counts[c] -= 1;
            p += stepLen(c, i);
            break;
        }
    }
    return p;
}

// Preference order from a waypoint of color i, by decreasing travel distance.
const prefer: [6][6]u6 = blk: {
    var t: [6][6]u6 = undefined;
    for (0..6) |i| {
        for (0..6) |k| t[i][k] = @intCast((i + 6 - k) % 6);
    }
    break :blk t;
};

fn colorIdx(c: u8) u6 {
    return switch (c) {
        'r' => 0,
        'o' => 1,
        'y' => 2,
        'g' => 3,
        'b' => 4,
        'v' => 5,
        else => unreachable,
    };
}

// Distance from a waypoint of color i to the next waypoint of color c:
// (c - i) mod 6, except 6 when the robot is already at that color.
fn stepLen(c: u6, i: u6) u64 {
    const d = (@as(u32, c) + 6 - i) % 6;
    return if (d == 0) 6 else d;
}

pub fn main() !void {
    const input = std.mem.trim(u8, data, " \n\r\t");
    print("part 1: {d}\n", .{run(input)});
    print("part 2: {d}\n", .{runGreedy(input)});
    print("instructions: {d}\n", .{input.len});
}

test "day 2 examples" {
    const examples = [_]struct { prog: []const u8, want: u64 }{
        .{ .prog = "obbvb", .want = 16 },
        .{ .prog = "roygbv", .want = 11 },
        .{ .prog = "vbgyor", .want = 30 },
        .{ .prog = "vvvvvv", .want = 35 },
    };
    for (examples) |e| try std.testing.expectEqual(e.want, run(e.prog));
}

test "day 2 greedy examples" {
    // groovyyoyo/roygbv x3 state only the distance, not the arrangement
    const examples = [_]struct { prog: []const u8, want: u64 }{
        .{ .prog = "rybryb", .want = 32 },
        .{ .prog = "vrvbvg", .want = 33 },
        .{ .prog = "groovyyoyo", .want = 55 },
        .{ .prog = "roygbvroygbvroygbv", .want = 103 },
    };
    for (examples) |e| try std.testing.expectEqual(e.want, runGreedy(e.prog));
}

// Useful stdlib functions
const print = std.debug.print;

// Generated from template/template.zig.
// Run `zig build generate` to update.
// Only unmodified days will be updated.
