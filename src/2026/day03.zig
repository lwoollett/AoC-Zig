const std = @import("std");

const data = @embedFile("data/day03.txt");

const MAX_ROWS = 256;
const MAX_TREES = 4096; // input has 1536

fn parseMap(text: []const u8, rows: *[MAX_ROWS][]const u8) usize {
    var n: usize = 0;
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |line| {
        const l = std.mem.trim(u8, line, "\r");
        if (l.len == 0) continue;
        rows[n] = l;
        n += 1;
    }
    return n;
}

// Count grid-aligned squares whose four corners are all trees. Trees are
// grouped per main diagonal (r - c): a pair of trees on one diagonal at row
// distance s is the TL/BR diagonal of exactly one square, whose other corners
// are (r1, c2) and (r2, c1) — so every square is counted exactly once.
fn countSquares(map: []const []const u8) u64 {
    const h = map.len;
    if (h == 0) return 0;
    const w = map[0].len;
    var total: u64 = 0;
    var diag: [MAX_ROWS]usize = undefined;
    var k: usize = 0; // k = r - c + w - 1
    while (k < h + w - 1) : (k += 1) {
        var n: usize = 0;
        var r: usize = if (k + 1 >= w) k + 1 - w else 0;
        while (r < h and r <= k) : (r += 1) {
            if (map[r][r + w - 1 - k] == '#') {
                diag[n] = r;
                n += 1;
            }
        }
        for (diag[0..n], 0..) |r1, i| {
            for (diag[i + 1 .. n]) |r2| {
                const c1 = r1 + w - 1 - k;
                const c2 = r2 + w - 1 - k;
                if (map[r1][c2] == '#' and map[r2][c1] == '#') total += 1;
            }
        }
    }
    return total;
}

// Part 2: squares at any rotation. Every pair of trees with |dx| and |dy|
// of the same parity is the diagonal of exactly one lattice square; its other
// corners are ((x1+x2-+dy)/2, (y1+y2+-dx)/2). Each square has two diagonals,
// so the pair count is halved.
fn countSquaresAny(map: []const []const u8) u64 {
    const h = map.len;
    if (h == 0) return 0;
    var tx: [MAX_TREES]i32 = undefined;
    var ty: [MAX_TREES]i32 = undefined;
    var n: usize = 0;
    for (map, 0..) |row, y| {
        for (row, 0..) |cell, x| {
            if (cell == '#') {
                tx[n] = @intCast(x);
                ty[n] = @intCast(y);
                n += 1;
            }
        }
    }
    var total: u64 = 0;
    for (0..n) |i| {
        for (i + 1..n) |j| {
            const dx = tx[j] - tx[i];
            const dy = ty[j] - ty[i];
            if ((dx ^ dy) & 1 != 0) continue; // other corners off-lattice
            const x3 = @divExact(tx[i] + tx[j] - dy, 2);
            const y3 = @divExact(ty[i] + ty[j] + dx, 2);
            const x4 = @divExact(tx[i] + tx[j] + dy, 2);
            const y4 = @divExact(ty[i] + ty[j] - dx, 2);
            if (isTree(map, x3, y3) and isTree(map, x4, y4)) total += 1;
        }
    }
    return total / 2;
}

fn isTree(map: []const []const u8, x: i32, y: i32) bool {
    if (x < 0 or y < 0) return false;
    const yy: usize = @intCast(y);
    const xx: usize = @intCast(x);
    if (yy >= map.len or xx >= map[yy].len) return false;
    return map[yy][xx] == '#';
}

pub fn main() !void {
    var rows: [MAX_ROWS][]const u8 = undefined;
    const n = parseMap(data, &rows);
    const map = rows[0..n];
    var trees: usize = 0;
    for (map) |row| trees += count(u8, row, "#");
    print("part 1: {d}\n", .{countSquares(map)});
    print("part 2: {d}\n", .{countSquaresAny(map)});
    print("grid: {d}x{d}, {d} trees\n", .{ map.len, map[0].len, trees });
}

test "day 3 examples" {
    const cases = [_]struct { map: []const u8, want: u64 }{
        .{ .map = "#...#\n.....\n.....\n.....\n#...#", .want = 1 },
        .{ .map = ".#..#\n.....\n.....\n.#..#\n.....", .want = 1 },
        .{ .map = ".....\n.....\n.##..\n.##..\n.....", .want = 1 },
        .{ .map = "#.###\n.##.#\n##.##\n.#.#.\n.##.#", .want = 1 },
        .{ .map = "#..#\n.##.\n.##.\n#..#", .want = 2 },
        .{ .map = "#...#\n.....\n..#.#\n.....\n#.#.#", .want = 2 },
        .{ .map = "#...#..\n.......\n..#...#\n.......\n#...#..\n.......\n..#...#", .want = 2 },
        .{ .map = ".##..\n.##.#\n.....\n#.##.\n..##.", .want = 2 },
        .{ .map = "#.#.#\n.....\n#.#.#\n.....\n#.#.#", .want = 5 },
        .{ .map = "#####\n#####\n#####\n#####\n#####", .want = 30 },
    };
    for (cases) |c| {
        var rows: [MAX_ROWS][]const u8 = undefined;
        const n = parseMap(c.map, &rows);
        try std.testing.expectEqual(c.want, countSquares(rows[0..n]));
    }
}

test "day 3 rotated examples" {
    const cases = [_]struct { map: []const u8, want: u64 }{
        .{ .map = "#...#\n.....\n.....\n.....\n#...#", .want = 1 },
        .{ .map = ".#...\n....#\n.....\n#....\n...#.", .want = 1 },
        .{ .map = "..#..\n.....\n#...#\n.....\n..#..", .want = 1 },
        .{ .map = "....#..\n.......\n#......\n.......\n......#\n.......\n..#....", .want = 1 },
        .{ .map = "#..#..#\n.......\n.......\n#..#..#\n.......\n.......\n#..#..#", .want = 6 },
        .{ .map = "..#....\n....#..\n.#....#\n...#...\n#....#.\n..#....\n....#..", .want = 6 },
        .{ .map = "#.###\n.##.#\n##.##\n.#.#.\n.##.#", .want = 5 },
        .{ .map = "#######\n#######\n#######\n#######\n#######\n#######\n#######", .want = 196 },
    };
    for (cases) |c| {
        var rows: [MAX_ROWS][]const u8 = undefined;
        const n = parseMap(c.map, &rows);
        try std.testing.expectEqual(c.want, countSquaresAny(rows[0..n]));
    }
}

// Useful stdlib functions
const print = std.debug.print;
const count = std.mem.count;

// Generated from template/template.zig.
// Run `zig build generate` to update.
// Only unmodified days will be updated.
