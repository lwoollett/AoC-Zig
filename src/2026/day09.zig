const std = @import("std");

const data = @embedFile("data/day09.txt");

const MAX_W = 256;
const MAX_H = 256;

// Direction bits: 0=up 1=down 2=left 3=right.
const UP: u8 = 1;
const DOWN: u8 = 2;
const LEFT: u8 = 4;
const RIGHT: u8 = 8;

fn opens(tile: u8) u8 {
    return switch (tile) {
        '|' => UP | DOWN,
        '-' => LEFT | RIGHT,
        'F' => DOWN | RIGHT,
        '7' => DOWN | LEFT,
        'L' => UP | RIGHT,
        'J' => UP | LEFT,
        else => unreachable, // only known trace tiles
    };
}

fn shapeOf(mask: u8) u8 {
    return switch (mask) {
        UP | DOWN => '|',
        LEFT | RIGHT => '-',
        DOWN | RIGHT => 'F',
        DOWN | LEFT => '7',
        UP | RIGHT => 'L',
        UP | LEFT => 'J',
        else => unreachable, // traces connect exactly two directions
    };
}

fn baseTime(tile: u8) u64 {
    return switch (tile) {
        '|' => 2,
        '-' => 3,
        'F' => 5,
        '7' => 7,
        'L' => 11,
        'J' => 13,
        else => unreachable, // only trace tiles are scored
    };
}

fn parseGrid(text: []const u8, grid: *[MAX_H][MAX_W]u8, dims: *[2]usize) void {
    var h: usize = 0;
    var w: usize = 0;
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |line_raw| {
        const line = std.mem.trim(u8, line_raw, "\r ");
        if (line.len == 0) continue;
        @memcpy(grid[h][0..line.len], line);
        w = @max(w, line.len);
        h += 1;
    }
    dims.* = .{ h, w };
}

// Constraint propagation: every trace connects exactly two directions, and
// connections are symmetric. For a '.' tile, a direction is allowed when the
// neighbor could open toward it, and forced when a known pipe already opens
// toward it. Exactly-two-allowed or exactly-two-forced pins the shape.
fn deduce(grid: *[MAX_H][MAX_W]u8, h: usize, w: usize) void {
    const dr = [_]isize{ -1, 1, 0, 0 };
    const dc = [_]isize{ 0, 0, -1, 1 };
    const bit = [_]u8{ UP, DOWN, LEFT, RIGHT };
    const opposite = [_]u8{ DOWN, UP, RIGHT, LEFT };
    var changed = true;
    while (changed) {
        changed = false;
        for (0..h) |r| {
            for (0..w) |c| {
                if (grid[r][c] != '.') continue;
                var allowed: u8 = 0;
                var forced: u8 = 0;
                for (0..4) |d| {
                    const nr = @as(isize, @intCast(r)) + dr[d];
                    const nc = @as(isize, @intCast(c)) + dc[d];
                    if (nr < 0 or nc < 0 or nr >= @as(isize, @intCast(h)) or nc >= @as(isize, @intCast(w))) continue;
                    const n = grid[@intCast(nr)][@intCast(nc)];
                    if (n == '#') continue;
                    if (n == '.') {
                        allowed |= bit[d];
                        continue;
                    }
                    if (opens(n) & opposite[d] != 0) {
                        allowed |= bit[d];
                        forced |= bit[d];
                    }
                }
                const na = @popCount(allowed);
                const nf = @popCount(forced);
                if (nf > 2 or na < 2) unreachable; // invalid mainboard
                var shape: ?u8 = null;
                if (na == 2) shape = shapeOf(allowed);
                if (nf == 2) shape = shapeOf(forced);
                if (shape) |s| {
                    grid[r][c] = s;
                    changed = true;
                }
            }
        }
    }
}

fn printTime(grid: *const [MAX_H][MAX_W]u8, h: usize, w: usize) u64 {
    var total: u64 = 0;
    for (0..h) |r| {
        for (0..w) |c| {
            const t = grid[r][c];
            if (t == '#' or t == '.') continue;
            const factor: u64 = 1 + r + 1000 * c;
            total += baseTime(t) * factor;
        }
    }
    return total;
}

fn solve(text: []const u8) u64 {
    var grid: [MAX_H][MAX_W]u8 = undefined;
    var dims: [2]usize = undefined;
    parseGrid(text, &grid, &dims);
    deduce(&grid, dims[0], dims[1]);
    return printTime(&grid, dims[0], dims[1]);
}

fn deducedGrid(text: []const u8, out: *[MAX_H][MAX_W]u8, dims: *[2]usize) void {
    parseGrid(text, out, dims);
    deduce(out, dims[0], dims[1]);
}

// ---- Part 2: complete every damaged trace into one closed loop ----

const MAX_DOTS = 4096;
const NO_DOT = std.math.maxInt(u32);

const DIRBIT = [4]u8{ UP, DOWN, LEFT, RIGHT };
const DR = [4]i32{ -1, 1, 0, 0 };
const DC = [4]i32{ 0, 0, -1, 1 };

fn oppositeDir(bit: u8) u8 {
    return switch (bit) {
        UP => DOWN,
        DOWN => UP,
        LEFT => RIGHT,
        RIGHT => LEFT,
        else => unreachable,
    };
}

const Loop = struct {
    ndots: usize = 0,
    total_slots: usize = 0,
    pos: [MAX_DOTS][2]u32 = @splat(.{ 0, 0 }),
    adj: [MAX_DOTS][4]u32 = @splat(@splat(NO_DOT)),
    slots: [MAX_DOTS]u8 = @splat(0),
    linked: [MAX_DOTS]u8 = @splat(0),
    conn: [MAX_DOTS]u8 = @splat(0),
    parent: [MAX_DOTS]u32 = @splat(0),
    csize: [MAX_DOTS]u32 = @splat(1),

    fn find(lp: *Loop, a: u32) u32 {
        var root = a;
        while (lp.parent[root] != root) root = lp.parent[root];
        var x = a;
        while (lp.parent[x] != root) {
            const next = lp.parent[x];
            lp.parent[x] = root;
            x = next;
        }
        return root;
    }

    fn unionDots(lp: *Loop, a: u32, b: u32) void {
        const ra = lp.find(a);
        const rb = lp.find(b);
        if (ra == rb) return;
        if (lp.csize[ra] < lp.csize[rb]) {
            lp.parent[ra] = rb;
            lp.csize[rb] += lp.csize[ra];
        } else {
            lp.parent[rb] = ra;
            lp.csize[ra] += lp.csize[rb];
        }
    }

    fn edgeUsable(lp: *Loop, i: usize, d: usize) bool {
        const j = lp.adj[i][d];
        if (j == NO_DOT) return false;
        if (lp.slots[j] == 0) return false;
        if (lp.linked[i] & DIRBIT[d] != 0) return false;
        const ri = lp.find(@intCast(i));
        if (ri == lp.find(j)) {
            // closing a cycle is only allowed as the very last connection
            return lp.csize[ri] == lp.ndots and lp.total_slots == 2;
        }
        return true;
    }

    fn forceEdge(lp: *Loop, i: usize, d: usize) void {
        const j = lp.adj[i][d];
        lp.slots[i] -= 1;
        lp.slots[j] -= 1;
        lp.total_slots -= 2;
        lp.linked[i] |= DIRBIT[d];
        lp.linked[j] |= oppositeDir(DIRBIT[d]);
        lp.unionDots(@intCast(i), j);
    }
};

// Chain contraction: known tiles form paths ("chains") whose two ends
// dangle at dots. Each chain is a mandatory edge between its two endpoint
// dots and fixes one connection direction at each.
fn contract(grid: *const [MAX_H][MAX_W]u8, h: usize, w: usize, lp: *Loop) void {
    var dotOf: [MAX_H][MAX_W]u32 = @splat(@splat(NO_DOT));
    var nd: usize = 0;
    for (0..h) |r| {
        for (0..w) |c| {
            if (grid[r][c] == '.') {
                dotOf[r][c] = @intCast(nd);
                lp.pos[nd] = .{ @intCast(r), @intCast(c) };
                nd += 1;
            }
        }
    }
    lp.ndots = nd;
    lp.total_slots = 0;
    lp.slots = @splat(2);
    for (0..nd) |i| lp.parent[i] = @intCast(i);
    lp.csize = @splat(1);

    for (0..nd) |i| {
        for (0..4) |d| {
            const nr = @as(i32, @intCast(lp.pos[i][0])) + DR[d];
            const nc = @as(i32, @intCast(lp.pos[i][1])) + DC[d];
            if (nr < 0 or nc < 0 or nr >= @as(i32, @intCast(h)) or nc >= @as(i32, @intCast(w))) continue;
            lp.adj[i][d] = dotOf[@intCast(nr)][@intCast(nc)];
        }
    }

    var visited: [MAX_H][MAX_W]bool = @splat(@splat(false));
    var stack: [MAX_H * MAX_W]u32 = undefined;
    for (0..h) |r| {
        for (0..w) |c| {
            if (grid[r][c] == '#' or grid[r][c] == '.') continue;
            if (visited[r][c]) continue;
            var sp: usize = 0;
            stack[sp] = @as(u32, @intCast(r)) * MAX_W + @as(u32, @intCast(c));
            sp += 1;
            visited[r][c] = true;
            var ends: [2]u32 = undefined;
            var endDirs: [2]u8 = undefined;
            var nends: usize = 0;
            while (sp > 0) {
                sp -= 1;
                const p = stack[sp];
                const cr: usize = p / MAX_W;
                const cc: usize = p % MAX_W;
                const op = opens(grid[cr][cc]);
                for (0..4) |d| {
                    if (op & DIRBIT[d] == 0) continue;
                    const nr = @as(i32, @intCast(cr)) + DR[d];
                    const nc = @as(i32, @intCast(cc)) + DC[d];
                    const nt = grid[@intCast(nr)][@intCast(nc)];
                    if (nt == '#') unreachable; // opening into obstruction
                    if (nt == '.') {
                        if (nends < 2) {
                            ends[nends] = dotOf[@intCast(nr)][@intCast(nc)];
                            endDirs[nends] = oppositeDir(DIRBIT[d]);
                        }
                        nends += 1;
                        continue;
                    }
                    if (opens(nt) & oppositeDir(DIRBIT[d]) == 0) unreachable; // unmatched opening
                    if (!visited[@intCast(nr)][@intCast(nc)]) {
                        visited[@intCast(nr)][@intCast(nc)] = true;
                        stack[sp] = @as(u32, @intCast(nr)) * MAX_W + @as(u32, @intCast(nc));
                        sp += 1;
                    }
                }
            }
            if (nends != 2) unreachable; // chain must dangle at exactly two dots
            lp.conn[ends[0]] |= endDirs[0];
            lp.conn[ends[1]] |= endDirs[1];
            lp.slots[ends[0]] = 2 - @popCount(lp.conn[ends[0]]);
            lp.slots[ends[1]] = 2 - @popCount(lp.conn[ends[1]]);
            lp.unionDots(ends[0], ends[1]);
        }
    }
    for (0..nd) |i| lp.total_slots += lp.slots[i];
    if (lp.total_slots % 2 != 0) unreachable; // slots must pair up
}

// Propagate: a dot whose remaining slots equal its usable candidate
// directions takes all of them; a same-component edge would close a cycle
// and is forbidden unless it is the final connection of the whole loop.
fn propagateLoop(lp: *Loop) void {
    var changed = true;
    while (changed) {
        changed = false;
        for (0..lp.ndots) |i| {
            if (lp.slots[i] == 0) continue;
            var cand: [4]usize = undefined;
            var nc: usize = 0;
            for (0..4) |d| {
                if (lp.edgeUsable(i, d)) {
                    cand[nc] = d;
                    nc += 1;
                }
            }
            if (nc < lp.slots[i]) unreachable; // stuck: no valid completion
            if (nc == lp.slots[i]) {
                for (cand[0..nc]) |d| {
                    if (lp.linked[i] & DIRBIT[d] != 0) continue;
                    if (!lp.edgeUsable(i, d)) continue;
                    lp.forceEdge(i, d);
                    changed = true;
                }
            }
        }
    }
}

// Paint the resolved dots, verify the board is one closed cycle, and score.
fn completeLoop(grid: *[MAX_H][MAX_W]u8, h: usize, w: usize) u64 {
    var lp: Loop = .{};
    contract(grid, h, w, &lp);
    propagateLoop(&lp);
    if (lp.total_slots != 0) unreachable; // propagation left the loop open
    for (0..lp.ndots) |i| {
        const mask = lp.conn[i] | lp.linked[i];
        if (@popCount(mask) != 2) unreachable;
        grid[lp.pos[i][0]][lp.pos[i][1]] = shapeOf(mask);
    }

    // walk the loop once; it must pass through every trace tile
    var traces: usize = 0;
    for (0..h) |r| {
        for (0..w) |c| {
            const t = grid[r][c];
            if (t != '#' and t != '.') traces += 1;
        }
    }
    var start: u32 = 0;
    outer: for (0..h) |r| {
        for (0..w) |c| {
            if (grid[r][c] != '#' and grid[r][c] != '.') {
                start = @as(u32, @intCast(r)) * MAX_W + @as(u32, @intCast(c));
                break :outer;
            }
        }
    }
    var prev: u32 = std.math.maxInt(u32);
    var cur = start;
    var steps: usize = 0;
    while (true) {
        const cr: usize = cur / MAX_W;
        const cc: usize = cur % MAX_W;
        const op = opens(grid[cr][cc]);
        var moved = false;
        for (0..4) |d| {
            if (op & DIRBIT[d] == 0) continue;
            const nr = @as(i32, @intCast(cr)) + DR[d];
            const nc = @as(i32, @intCast(cc)) + DC[d];
            if (nr < 0 or nc < 0 or nr >= @as(i32, @intCast(h)) or nc >= @as(i32, @intCast(w))) unreachable;
            const np = @as(u32, @intCast(nr)) * MAX_W + @as(u32, @intCast(nc));
            if (np == prev) continue;
            prev = cur;
            cur = np;
            steps += 1;
            moved = true;
            break;
        }
        if (!moved) unreachable; // dead end
        if (cur == start) break;
    }
    if (steps != traces) unreachable; // not a single cycle

    return printTime(grid, h, w);
}

pub fn main() !void {
    var grid: [MAX_H][MAX_W]u8 = undefined;
    var dims: [2]usize = undefined;
    deducedGrid(data, &grid, &dims);
    var known: usize = 0;
    var damaged: usize = 0;
    var obstructions: usize = 0;
    for (0..dims[0]) |r| {
        for (0..dims[1]) |c| {
            switch (grid[r][c]) {
                '#' => obstructions += 1,
                '.' => damaged += 1,
                else => known += 1,
            }
        }
    }
    print("part 1: {d}\n", .{printTime(&grid, dims[0], dims[1])});
    print("part 2: {d}\n", .{completeLoop(&grid, dims[0], dims[1])});
    print("grid: {d}x{d}, {d} traces, {d} obstructions\n", .{ dims[0], dims[1], known, obstructions });
}

test "day 9 example 1" {
    const input =
        \\...#..
        \\......
        \\F...F.
        \\L..7..
        \\......
        \\...#..
    ;
    try std.testing.expectEqual(@as(u64, 290521), solve(input));
    var grid: [MAX_H][MAX_W]u8 = undefined;
    var dims: [2]usize = undefined;
    deducedGrid(input, &grid, &dims);
    const want =
        \\F-7#F7
        \\L.....
        \\F..JF.
        \\L..7..
        \\F.....
        \\L-J#LJ
    ;
    var lines = std.mem.splitScalar(u8, want, '\n');
    var r: usize = 0;
    while (lines.next()) |line| : (r += 1) {
        try std.testing.expectEqualStrings(line, grid[r][0..line.len]);
    }
}

test "day 9 example 2" {
    const input =
        \\F-7
        \\|#|
        \\L-J
    ;
    try std.testing.expectEqual(@as(u64, 50104), solve(input));
}

test "day 9 example 3" {
    const input =
        \\..........
        \\.|.F..|...
        \\..|....-..
        \\...L.F-..J
        \\L...#...-.
        \\.....-...|
        \\..7#L..|..
        \\|.........
        \\..||..-.-.
        \\..........
    ;
    try std.testing.expectEqual(@as(u64, 1853455), solve(input));
    var grid: [MAX_H][MAX_W]u8 = undefined;
    var dims: [2]usize = undefined;
    deducedGrid(input, &grid, &dims);
    const want =
        \\F7F-.....7
        \\|||F..|L..
        \\..||FJL-..
        \\...LJF-..J
        \\L..7#L..-7
        \\F..JF-.F7|
        \\|F7#L..|||
        \\|||F...JLJ
        \\||||..---7
        \\LJLJL----J
    ;
    var lines = std.mem.splitScalar(u8, want, '\n');
    var r: usize = 0;
    while (lines.next()) |line| : (r += 1) {
        try std.testing.expectEqualStrings(line, grid[r][0..line.len]);
    }
}

// Useful stdlib functions
const print = std.debug.print;

// Generated from template/template.zig.
// Run `zig build generate` to update.
// Only unmodified days will be updated.
