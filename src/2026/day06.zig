const std = @import("std");

const data = @embedFile("data/day06.txt");

const MAX_ID = 4096;
const UNREACHED = std.math.maxInt(u32);

fn intSqrt(n: usize) usize {
    var r: usize = 0;
    while ((r + 1) * (r + 1) <= n) r += 1;
    return r;
}

fn parseInt(s: []const u8) u32 {
    return std.fmt.parseInt(u32, s, 10) catch unreachable;
}

fn addEdge(adj: *[MAX_ID][4]u32, deg: *[MAX_ID]u32, a: u32, b: u32) void {
    for (adj[a][0..deg[a]]) |x| {
        if (x == b) return; // duplicate
    }
    adj[a][deg[a]] = b; // index-out-of-bounds here would flag a non-grid degree
    deg[a] += 1;
}

// Returns the number of distinct lights referenced.
fn parseManual(text: []const u8, adj: *[MAX_ID][4]u32, deg: *[MAX_ID]u32) usize {
    var n: usize = 0;
    var seen: [MAX_ID]bool = @splat(false);
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |line| {
        const l = std.mem.trim(u8, line, "\r ");
        if (l.len == 0) continue;
        const dash = std.mem.indexOfScalar(u8, l, '-').?;
        const a = parseInt(l[0..dash]);
        if (!seen[a]) {
            seen[a] = true;
            n += 1;
        }
        var rights = std.mem.splitScalar(u8, l[dash + 1 ..], ',');
        while (rights.next()) |rs| {
            const b = parseInt(std.mem.trim(u8, rs, " "));
            if (!seen[b]) {
                seen[b] = true;
                n += 1;
            }
            addEdge(adj, deg, a, b);
            addEdge(adj, deg, b, a);
        }
    }
    return n;
}

fn bfsFrom(start: u32, adj: *const [MAX_ID][4]u32, deg: *const [MAX_ID]u32, d: *[MAX_ID]u32) void {
    @memset(d, UNREACHED);
    var queue: [MAX_ID]u32 = undefined;
    var head: usize = 0;
    var tail: usize = 0;
    d[start] = 0;
    queue[tail] = start;
    tail += 1;
    while (head < tail) {
        const u = queue[head];
        head += 1;
        for (adj[u][0..deg[u]]) |v| {
            if (d[v] == UNREACHED) {
                d[v] = d[u] + 1;
                queue[tail] = v;
                tail += 1;
            }
        }
    }
}

// The grid graph is a square L x L layout of the n = L*L lights. Corners are
// the degree-2 nodes; grid distance is Manhattan, so the center light is the
// unique node at distance L-1 from all four corners.
fn centerLight(text: []const u8) u32 {
    var adj: [MAX_ID][4]u32 = @splat(@splat(0));
    var deg: [MAX_ID]u32 = @splat(0);
    const n = parseManual(text, &adj, &deg);
    const L = intSqrt(n);

    var corners: [4]u32 = undefined;
    var nc: usize = 0;
    for (0..MAX_ID) |id| {
        if (deg[id] == 2) {
            corners[nc] = @intCast(id); // index OOB flags != 4 corners
            nc += 1;
        }
    }

    var dists: [4][MAX_ID]u32 = @splat(@splat(UNREACHED));
    for (corners, 0..) |c, i| {
        bfsFrom(c, &adj, &deg, &dists[i]);
    }

    var found: u32 = 0;
    var matches: usize = 0;
    for (0..MAX_ID) |id| {
        if (deg[id] == 0) continue;
        var all = true;
        for (&dists) |*d| {
            if (d[id] != L - 1) {
                all = false;
                break;
            }
        }
        if (all) {
            found = @intCast(id);
            matches += 1;
        }
    }
    if (matches != 1) unreachable; // center must be unique
    return found;
}

const Anchor = struct { id: u32, x: i32, y: i32 };

// One of the 8 rotations/reflections of the L x L internal grid.
fn mapOrient(t: usize, L: i32, r: i32, c: i32) [2]i32 {
    return switch (t) {
        0 => .{ r, c },
        1 => .{ r, L - 1 - c },
        2 => .{ L - 1 - r, c },
        3 => .{ L - 1 - r, L - 1 - c },
        4 => .{ c, r },
        5 => .{ c, L - 1 - r },
        6 => .{ L - 1 - c, r },
        7 => .{ L - 1 - c, L - 1 - r },
        else => unreachable,
    };
}

// Reconstruct internal grid coordinates from distances to two adjacent
// corners A=(0,0) and B=(0,L-1): dA = r+c, dB = r+L-1-c, so
// c = (dA - dB + L-1)/2 and r = dA - c. Then find the unique dihedral
// orientation + translation matching the three anchors, and map `target`.
fn orientTarget(text: []const u8, target: u32, anchors: [3]Anchor) [2]i32 {
    var adj: [MAX_ID][4]u32 = @splat(@splat(0));
    var deg: [MAX_ID]u32 = @splat(0);
    const n = parseManual(text, &adj, &deg);
    const L: u32 = @intCast(intSqrt(n));

    var corners: [4]u32 = undefined;
    var nc: usize = 0;
    for (0..MAX_ID) |id| {
        if (deg[id] == 2) {
            corners[nc] = @intCast(id); // index OOB flags != 4 corners
            nc += 1;
        }
    }

    var dists: [4][MAX_ID]u32 = @splat(@splat(UNREACHED));
    for (corners, 0..) |c, i| {
        bfsFrom(c, &adj, &deg, &dists[i]);
    }

    // Adjacent corners are L-1 apart; opposite corners 2(L-1).
    var ai: usize = 99;
    var bi: usize = 99;
    for (0..4) |i| {
        for (i + 1..4) |j| {
            if (dists[i][corners[j]] == L - 1) {
                ai = i;
                bi = j;
            }
        }
    }
    if (ai == 99) unreachable;

    var cr: [MAX_ID]i32 = @splat(-1);
    var cc: [MAX_ID]i32 = @splat(-1);
    var cells: [64][64]bool = @splat(@splat(false));
    for (0..MAX_ID) |id| {
        if (deg[id] == 0) continue;
        const dA: i32 = @intCast(dists[ai][id]);
        const dB: i32 = @intCast(dists[bi][id]);
        const c: i32 = @divExact(dA + @as(i32, @intCast(L)) - 1 - dB, 2);
        const r: i32 = dA - c;
        if (r < 0 or r >= L or c < 0 or c >= L) unreachable;
        if (cells[@intCast(r)][@intCast(c)]) unreachable; // not a bijection
        cells[@intCast(r)][@intCast(c)] = true;
        cr[id] = r;
        cc[id] = c;
    }

    const Li: i32 = @intCast(L);
    var answer: [2]i32 = .{ 0, 0 };
    var matches: usize = 0;
    for (0..8) |t| {
        const m0 = mapOrient(t, Li, cr[anchors[0].id], cc[anchors[0].id]);
        const tx = anchors[0].x - m0[0];
        const ty = anchors[0].y - m0[1];
        var ok = true;
        for (anchors[1..]) |an| {
            const m = mapOrient(t, Li, cr[an.id], cc[an.id]);
            if (m[0] + tx != an.x or m[1] + ty != an.y) {
                ok = false;
                break;
            }
        }
        if (ok) {
            const m = mapOrient(t, Li, cr[target], cc[target]);
            answer = .{ m[0] + tx, m[1] + ty };
            matches += 1;
        }
    }
    if (matches != 1) unreachable; // anchors must pin exactly one orientation
    return answer;
}

pub fn main() !void {
    var adj: [MAX_ID][4]u32 = @splat(@splat(0));
    var deg: [MAX_ID]u32 = @splat(0);
    const n = parseManual(data, &adj, &deg);
    var edges: usize = 0;
    for (0..MAX_ID) |id| edges += deg[id];
    print("part 1: {d}\n", .{centerLight(data)});
    const anchors = [3]Anchor{
        .{ .id = 1, .x = 47, .y = 30 },
        .{ .id = 2, .x = 29, .y = 59 },
        .{ .id = 3, .x = 56, .y = 35 },
    };
    const xy = orientTarget(data, 2026, anchors);
    print("part 2: {d},{d}\n", .{ xy[0], xy[1] });
    print("grid: {d} lights, {d} edges, side {d}\n", .{ n, edges / 2, intSqrt(n) });
}

test "day 6 example" {
    const example =
        \\7-8
        \\6-9,8
        \\1-4,6
        \\5-7,6,2
        \\9-2,4
        \\3-1
        \\8-3
    ;
    try std.testing.expectEqual(@as(u32, 6), centerLight(example));
    const anchors = [3]Anchor{
        .{ .id = 1, .x = 11, .y = 20 },
        .{ .id = 2, .x = 10, .y = 22 },
        .{ .id = 3, .x = 12, .y = 20 },
    };
    try std.testing.expectEqual([2]i32{ 12, 22 }, orientTarget(example, 7, anchors));
}

// Useful stdlib functions
const print = std.debug.print;

// Generated from template/template.zig.
// Run `zig build generate` to update.
// Only unmodified days will be updated.
