const std = @import("std");

const data = @embedFile("data/day02.txt");

// Waypoints cycle r,o,y,g,b,v (indices 0..5). The robot starts at a red
// waypoint (position 0). Each instruction char is a color: travel to the next
// waypoint of that color, i.e. d steps where d = (idx - p) mod 6, except d = 6
// when the robot is already at that color. The total distance equals the final
// position, so simulating positions is all that's needed.
fn run(program: []const u8) u64 {
    var p: u64 = 0;
    for (program) |c| p += stepLen(colorIdx(c), @intCast(p % 6));
    return p;
}

// Part 2: rearrange the program so every instruction is the one that travels
// the furthest from the current position. Colors give distinct distances from
// any position, so the greedy pick is unique: max d over colors still in stock.
fn runGreedy(program: []const u8) u64 {
    var counts: [6]u32 = @splat(0);
    for (program) |c| counts[colorIdx(c)] += 1;

    var p: u64 = 0;
    var left: usize = program.len;
    while (left > 0) {
        const i: u32 = @intCast(p % 6);
        var best: u6 = 0;
        var best_d: u64 = 0;
        for (counts, 0..) |n, c| {
            if (n == 0) continue;
            const d = stepLen(@intCast(c), i);
            if (d > best_d) {
                best_d = d;
                best = @intCast(c);
            }
        }
        counts[best] -= 1;
        p += best_d;
        left -= 1;
    }
    return p;
}

fn colorIdx(c: u8) u8 {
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

// Distance from a waypoint of color i to the next waypoint of color c.
fn stepLen(c: u32, i: u32) u64 {
    const d = (c + 6 - i) % 6;
    return if (d == 0) 6 else d;
}

pub fn main() !void {
    // examples from the puzzle
    const examples = [_]struct { prog: []const u8, want: u64 }{
        .{ .prog = "obbvb", .want = 16 },
        .{ .prog = "roygbv", .want = 11 },
        .{ .prog = "vbgyor", .want = 30 },
        .{ .prog = "vvvvvv", .want = 35 },
    };
    for (examples) |e| {
        const got = run(e.prog);
        if (got != e.want) {
            print("example {s}: got {d}, want {d}\n", .{ e.prog, got, e.want });
            return error.ExampleFailed;
        }
    }

    // part 2 examples (groovyyoyo/roygbv x3 state only the distance)
    const greedy_examples = [_]struct { prog: []const u8, want: u64 }{
        .{ .prog = "rybryb", .want = 32 },
        .{ .prog = "vrvbvg", .want = 33 },
        .{ .prog = "groovyyoyo", .want = 55 },
        .{ .prog = "roygbvroygbvroygbv", .want = 103 },
    };
    for (greedy_examples) |e| {
        const got = runGreedy(e.prog);
        if (got != e.want) {
            print("greedy example {s}: got {d}, want {d}\n", .{ e.prog, got, e.want });
            return error.ExampleFailed;
        }
    }

    const input = std.mem.trim(u8, data, " \n\r\t");
    print("part 1: {d}\n", .{run(input)});
    print("part 2: {d}\n", .{runGreedy(input)});
    print("instructions: {d}\n", .{input.len});
}

// Useful stdlib functions
const print = std.debug.print;

// Generated from template/template.zig.
// Run `zig build generate` to update.
// Only unmodified days will be updated.
