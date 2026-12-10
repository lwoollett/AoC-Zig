const std = @import("std");

const data = @embedFile("data/day10.txt");

const MAX_W = 128;
const MAX_H = 64;
const MAX_AGENTS = 32;

const print = std.debug.print;

const Pos = struct { r: usize, c: usize };

// Cost for a robot that cannot reach a shelter (regions split into balanced
// disconnected components). Large enough to never be chosen, small enough to
// keep Hungarian arithmetic exact.
const UNREACHABLE: i64 = 1 << 40;

// Each region: BFS shortest paths from every robot to every shelter over
// passable tiles (anything but '#'), then a minimum-cost perfect matching
// (robots to distinct shelters). The per-robot BFS distances are a lower
// bound on any schedule's step count, and moving robots one at a time
// achieves it, so the region optimum is the assignment optimum.
fn solve(text: []const u8, verbose: bool) u64 {
    var grid: [MAX_H][MAX_W]u8 = undefined;
    var product: u64 = 1;
    var h: usize = 0;
    var w: usize = 0;
    var region: usize = 0;
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |line_raw| {
        const line = std.mem.trim(u8, line_raw, "\r ");
        if (line.len == 0) {
            if (h > 0) {
                product *= regionMin(&grid, h, w, region, verbose);
                region += 1;
                h = 0;
                w = 0;
            }
            continue;
        }
        if (h == 0) {
            for (&grid) |*row| @memset(row, '#');
        }
        @memcpy(grid[h][0..line.len], line);
        w = @max(w, line.len);
        h += 1;
    }
    if (h > 0) product *= regionMin(&grid, h, w, region, verbose);
    return product;
}

fn regionMin(grid: *const [MAX_H][MAX_W]u8, h: usize, w: usize, region: usize, verbose: bool) u64 {
    var robots: [MAX_AGENTS]Pos = undefined;
    var shelters: [MAX_AGENTS]Pos = undefined;
    var n: usize = 0;
    var m: usize = 0;
    for (0..h) |r| {
        for (0..w) |c| {
            switch (grid[r][c]) {
                '@' => {
                    robots[n] = .{ .r = r, .c = c };
                    n += 1;
                },
                'S' => {
                    shelters[m] = .{ .r = r, .c = c };
                    m += 1;
                },
                else => {},
            }
        }
    }
    std.debug.assert(n == m); // regions pair up robots and shelters
    var cost: [MAX_AGENTS][MAX_AGENTS]i64 = undefined;
    var dist: [MAX_H][MAX_W]i32 = undefined;
    for (robots[0..n], 0..) |rb, i| {
        bfs(grid, h, w, rb, &dist);
        for (shelters[0..n], 0..) |sh, j| {
            cost[i][j] = if (dist[sh.r][sh.c] >= 0) dist[sh.r][sh.c] else UNREACHABLE;
        }
    }
    const best = assign(&cost, n);
    std.debug.assert(best < UNREACHABLE / 2); // a perfect finite matching exists
    if (verbose) {
        print("region {d}: {d}x{d}, {d} robots, min {d}\n", .{ region, h, w, n, best });
    }
    return @intCast(best);
}

fn bfs(grid: *const [MAX_H][MAX_W]u8, h: usize, w: usize, start: Pos, dist: *[MAX_H][MAX_W]i32) void {
    for (dist) |*row| @memset(row, -1);
    var queue: [MAX_H * MAX_W]usize = undefined;
    var head: usize = 0;
    var tail: usize = 0;
    dist[start.r][start.c] = 0;
    queue[tail] = start.r * w + start.c;
    tail += 1;
    while (head < tail) {
        const idx = queue[head];
        head += 1;
        const r = idx / w;
        const c = idx % w;
        const d = dist[r][c] + 1;
        if (r > 0 and grid[r - 1][c] != '#' and dist[r - 1][c] < 0) {
            dist[r - 1][c] = d;
            queue[tail] = idx - w;
            tail += 1;
        }
        if (r + 1 < h and grid[r + 1][c] != '#' and dist[r + 1][c] < 0) {
            dist[r + 1][c] = d;
            queue[tail] = idx + w;
            tail += 1;
        }
        if (c > 0 and grid[r][c - 1] != '#' and dist[r][c - 1] < 0) {
            dist[r][c - 1] = d;
            queue[tail] = idx - 1;
            tail += 1;
        }
        if (c + 1 < w and grid[r][c + 1] != '#' and dist[r][c + 1] < 0) {
            dist[r][c + 1] = d;
            queue[tail] = idx + 1;
            tail += 1;
        }
    }
}

// Jonker-Volgenant-style Hungarian method (O(n^3)): row potentials u,
// column potentials v, column->row matching p, augmenting one row at a
// time along the shortest slack path.
fn assign(cost: *const [MAX_AGENTS][MAX_AGENTS]i64, n: usize) i64 {
    const INF = std.math.maxInt(i64);
    var u: [MAX_AGENTS + 1]i64 = @splat(0);
    var v: [MAX_AGENTS + 1]i64 = @splat(0);
    var p: [MAX_AGENTS + 1]usize = @splat(0);
    var way: [MAX_AGENTS + 1]usize = @splat(0);
    var i: usize = 1;
    while (i <= n) : (i += 1) {
        p[0] = i;
        var j0: usize = 0;
        var minv: [MAX_AGENTS + 1]i64 = @splat(INF);
        var used: [MAX_AGENTS + 1]bool = @splat(false);
        while (true) {
            used[j0] = true;
            const cur_row = p[j0];
            var delta: i64 = INF;
            var j1: usize = 0;
            var j: usize = 1;
            while (j <= n) : (j += 1) {
                if (used[j]) continue;
                const cur = cost[cur_row - 1][j - 1] - u[cur_row] - v[j];
                if (cur < minv[j]) {
                    minv[j] = cur;
                    way[j] = j0;
                }
                if (minv[j] < delta) {
                    delta = minv[j];
                    j1 = j;
                }
            }
            j = 0;
            while (j <= n) : (j += 1) {
                if (used[j]) {
                    u[p[j]] += delta;
                    v[j] -= delta;
                } else {
                    minv[j] -= delta;
                }
            }
            j0 = j1;
            if (p[j0] == 0) break;
        }
        while (true) {
            const j1 = way[j0];
            p[j0] = p[j1];
            j0 = j1;
            if (j0 == 0) break;
        }
    }
    var total: i64 = 0;
    var j: usize = 1;
    while (j <= n) : (j += 1) {
        if (p[j] != 0) total += cost[p[j] - 1][j - 1];
    }
    return total;
}

pub fn main() !void {
    print("part 1: {d}\n", .{solve(data, true)});
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    print("part 2: {d}\n", .{try solve2(arena.allocator(), data, true)});
}

// ---------- Part 2: broadcast mode ----------

// One instruction goes to every robot at once; each robot follows it if its
// own box allows, otherwise it waits. Shelters are ordinary passable tiles,
// so a sheltered robot that can follow an instruction leaves its shelter.
// Components are independent (one robot and one shelter each), so the state
// is just the tuple of robot positions under a shared word.

const MAX_ROBOTS = 16;
const MAX_BOX_CELLS = 2048; // largest input component: 1151 free cells
const MAX_SMALL_CELLS = 64; // components in regions with more than MAX_BFS_ROBOTS robots
const MAX_GROUPS = (MAX_ROBOTS + 3) / 4;
const MAX_BFS_ROBOTS = 5; // plain product BFS up to here, A* with exact group heuristics beyond

fn solve2(alloc: std.mem.Allocator, text: []const u8, verbose: bool) !u64 {
    var grid: [MAX_H][MAX_W]u8 = undefined;
    var product: u64 = 1;
    var h: usize = 0;
    var w: usize = 0;
    var region: usize = 0;
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |line_raw| {
        const line = std.mem.trim(u8, line_raw, "\r ");
        if (line.len == 0) {
            if (h > 0) {
                product *= try regionBroadcastMin(alloc, &grid, h, w, region, verbose);
                region += 1;
                h = 0;
                w = 0;
            }
            continue;
        }
        if (h == 0) {
            for (&grid) |*row| @memset(row, '#');
        }
        @memcpy(grid[h][0..line.len], line);
        w = @max(w, line.len);
        h += 1;
    }
    if (h > 0) product *= try regionBroadcastMin(alloc, &grid, h, w, region, verbose);
    return product;
}

fn bitsFor(n: usize) usize {
    var b: usize = 0;
    var v: usize = n - 1;
    while (v > 0) : (v >>= 1) b += 1;
    return b;
}

fn regionBroadcastMin(
    alloc: std.mem.Allocator,
    grid: *const [MAX_H][MAX_W]u8,
    h: usize,
    w: usize,
    region: usize,
    verbose: bool,
) !u64 {
    // Robots, shelters, and component labelling with per-component cell
    // indices (flood-fill discovery order; any bijection works for packing).
    var robots: [MAX_ROBOTS]Pos = undefined;
    var shelts: [MAX_ROBOTS]Pos = undefined;
    var nr: usize = 0;
    var ns: usize = 0;
    for (0..h) |r| {
        for (0..w) |c| {
            if (grid[r][c] == '@') {
                robots[nr] = .{ .r = r, .c = c };
                nr += 1;
            }
            if (grid[r][c] == 'S') {
                shelts[ns] = .{ .r = r, .c = c };
                ns += 1;
            }
        }
    }
    std.debug.assert(nr == ns); // balanced robots/shelters per region

    var comp: [MAX_H][MAX_W]i16 = undefined;
    var cidx: [MAX_H][MAX_W]u16 = undefined;
    var cells: [MAX_ROBOTS][MAX_BOX_CELLS]u16 = undefined; // comp -> cell (r*MAX_W+c)
    var nc: [MAX_ROBOTS]u16 = undefined;
    var ncomp: usize = 0;
    for (&comp) |*row| @memset(row, -1);
    var flood: [MAX_H * MAX_W]usize = undefined;
    const dr = [_]isize{ -1, 1, 0, 0 };
    const dc = [_]isize{ 0, 0, -1, 1 };
    for (0..h) |r| {
        for (0..w) |c| {
            if (grid[r][c] == '#' or comp[r][c] >= 0) continue;
            const id: i16 = @intCast(ncomp);
            var qh: usize = 0;
            var qt: usize = 0;
            comp[r][c] = id;
            cidx[r][c] = 0;
            cells[ncomp][0] = @intCast(r * MAX_W + c);
            nc[ncomp] = 1;
            flood[qt] = r * MAX_W + c;
            qt += 1;
            while (qh < qt) {
                const cell = flood[qh];
                qh += 1;
                const cr = cell / MAX_W;
                const cc = cell % MAX_W;
                for (0..4) |d| {
                    const rr = @as(isize, @intCast(cr)) + dr[d];
                    const ccol = @as(isize, @intCast(cc)) + dc[d];
                    if (rr < 0 or rr >= @as(isize, @intCast(h))) continue;
                    if (ccol < 0 or ccol >= @as(isize, @intCast(w))) continue;
                    const rn: usize = @intCast(rr);
                    const cn: usize = @intCast(ccol);
                    if (grid[rn][cn] == '#' or comp[rn][cn] >= 0) continue;
                    comp[rn][cn] = id;
                    cidx[rn][cn] = nc[ncomp];
                    cells[ncomp][nc[ncomp]] = @intCast(rn * MAX_W + cn);
                    nc[ncomp] += 1;
                    flood[qt] = rn * MAX_W + cn;
                    qt += 1;
                }
            }
            ncomp += 1;
        }
    }
    std.debug.assert(ncomp == nr); // one component per robot

    // Boxes: one per robot; each component holds exactly one robot and one
    // shelter, so robots never collide and evolve independently.
    var comp_counts: [MAX_ROBOTS]u8 = @splat(0);
    for (robots[0..nr]) |p| comp_counts[@intCast(comp[p.r][p.c])] += 1;
    for (shelts[0..ns]) |p| comp_counts[@intCast(comp[p.r][p.c])] += 1;
    for (comp_counts[0..ncomp]) |cnt| std.debug.assert(cnt == 2); // 1 robot + 1 shelter

    var box_comp: [MAX_ROBOTS]usize = undefined;
    var start_idx: [MAX_ROBOTS]u16 = undefined;
    var shel_idx: [MAX_ROBOTS]u16 = undefined;
    for (robots[0..nr], 0..) |p, i| {
        const ci: usize = @intCast(comp[p.r][p.c]);
        box_comp[i] = ci;
        start_idx[i] = cidx[p.r][p.c];
        std.debug.assert(nc[ci] <= MAX_BOX_CELLS);
    }
    for (shelts[0..ns]) |p| {
        const i: usize = blk: {
            for (robots[0..nr], 0..) |q, j| {
                if (comp[q.r][q.c] == comp[p.r][p.c]) break :blk j;
            }
            unreachable;
        };
        shel_idx[i] = cidx[p.r][p.c];
    }

    // Forward transition tables per robot: trans[w][pos] = next position.
    var trans: [MAX_ROBOTS][4][MAX_BOX_CELLS]u16 = undefined;
    for (robots[0..nr], 0..) |_, i| {
        const ci = box_comp[i];
        for (0..nc[ci]) |p| {
            const cell = cells[ci][p];
            const r = cell / MAX_W;
            const c = cell % MAX_W;
            for (0..4) |d| {
                const rn = @as(isize, @intCast(r)) + dr[d];
                const cn = @as(isize, @intCast(c)) + dc[d];
                if (rn >= 0 and rn < @as(isize, @intCast(h)) and
                    cn >= 0 and cn < @as(isize, @intCast(w)) and
                    grid[@intCast(rn)][@intCast(cn)] != '#')
                {
                    trans[i][d][p] = cidx[@intCast(rn)][@intCast(cn)];
                } else {
                    trans[i][d][p] = @intCast(p);
                }
            }
        }
    }

    // State packing: position of robot i occupies bits [shift[i], shift[i]+bits[i]).
    var shift: [MAX_ROBOTS]u6 = undefined;
    var bits: [MAX_ROBOTS]u5 = undefined;
    var mask: [MAX_ROBOTS]u64 = undefined;
    var total_bits: usize = 0;
    for (0..nr) |i| {
        const b = bitsFor(nc[box_comp[i]]);
        bits[i] = @intCast(b);
        mask[i] = (@as(u64, 1) << @intCast(b)) - 1;
        shift[i] = @intCast(total_bits);
        total_bits += b;
    }
    std.debug.assert(total_bits <= 64);

    var start_state: u64 = 0;
    var goal_state: u64 = 0;
    for (0..nr) |i| {
        start_state |= @as(u64, start_idx[i]) << shift[i];
        goal_state |= @as(u64, shel_idx[i]) << shift[i];
    }

    if (nr <= MAX_BFS_ROBOTS) {
        // Plain BFS over the product state (small enough in these regions).
        var visited = std.AutoHashMap(u64, void).init(alloc);
        defer visited.deinit();
        var queue: std.ArrayList(u64) = .empty;
        defer queue.deinit(alloc);
        try visited.put(start_state, {});
        try queue.append(alloc, start_state);
        var head: usize = 0;
        var depth: u64 = 0;
        while (head < queue.items.len) {
            const level = queue.items.len - head;
            for (0..level) |_| {
                const st = queue.items[head];
                head += 1;
                if (st == goal_state) {
                    if (verbose) {
                        print("region {d}: {d} robots, broadcast {d} (bfs, {d} states)\n", .{ region, nr, depth, visited.count() });
                    }
                    return depth;
                }
                for (0..4) |dir| {
                    var s: u64 = 0;
                    for (0..nr) |i| {
                        const p = (st >> shift[i]) & mask[i];
                        s |= @as(u64, trans[i][dir][@intCast(p)]) << shift[i];
                    }
                    if (!visited.contains(s)) {
                        try visited.put(s, {});
                        try queue.append(alloc, s);
                    }
                }
            }
            depth += 1;
        }
        return error.NoSolution;
    }

    // Many robots: A* over the product with an exact heuristic. Groups of four
    // consecutive robots get a backward BFS from their sub-goal, giving the
    // exact remaining word length for that group; the max over groups is an
    // admissible, consistent estimate of the remaining word length.
    std.debug.assert(nc[box_comp[0]] <= MAX_SMALL_CELLS);
    var predcnt: [MAX_ROBOTS][4][MAX_SMALL_CELLS]u8 = undefined;
    var predv: [MAX_ROBOTS][4][MAX_SMALL_CELLS][2]u16 = undefined;
    var gshift: [MAX_ROBOTS]u5 = undefined;
    var gmask: [MAX_ROBOTS]u32 = undefined;
    var grp: [MAX_ROBOTS]u8 = undefined;
    var ngroups: usize = 0;
    {
        var run: usize = 0;
        var curg: usize = 0;
        for (0..nr) |i| {
            std.debug.assert(nc[box_comp[i]] <= MAX_SMALL_CELLS);
            grp[i] = @intCast(i / 4);
            if (grp[i] != curg) {
                curg = grp[i];
                run = 0;
            }
            gshift[i] = @intCast(run);
            gmask[i] = (@as(u32, 1) << @intCast(bits[i])) - 1;
            run += bits[i];
            std.debug.assert(run <= 30);
            ngroups = grp[i] + 1;
        }
    }
    // Predecessors: p moves into q (p = q - step, if that cell is in the
    // component), or p = q when q + step is blocked. At most two each.
    for (0..nr) |i| {
        const ci = box_comp[i];
        for (0..nc[ci]) |q| {
            const cell = cells[ci][q];
            const r = cell / MAX_W;
            const c = cell % MAX_W;
            for (0..4) |d| {
                var cnt: u8 = 0;
                const backr = @as(isize, @intCast(r)) - dr[d];
                const backc = @as(isize, @intCast(c)) - dc[d];
                if (backr >= 0 and backr < @as(isize, @intCast(h)) and
                    backc >= 0 and backc < @as(isize, @intCast(w)) and
                    grid[@intCast(backr)][@intCast(backc)] != '#')
                {
                    predv[i][d][q][cnt] = cidx[@intCast(backr)][@intCast(backc)];
                    cnt += 1;
                }
                const fr = @as(isize, @intCast(r)) + dr[d];
                const fc = @as(isize, @intCast(c)) + dc[d];
                const blocked = fr < 0 or fr >= @as(isize, @intCast(h)) or
                    fc < 0 or fc >= @as(isize, @intCast(w)) or
                    grid[@intCast(fr)][@intCast(fc)] == '#';
                if (blocked) {
                    predv[i][d][q][cnt] = @intCast(q);
                    cnt += 1;
                }
                predcnt[i][d][q] = cnt;
            }
        }
    }

    var bdist: [MAX_GROUPS]std.AutoHashMap(u32, u32) = undefined;
    for (&bdist) |*m| m.* = std.AutoHashMap(u32, u32).init(alloc);
    defer for (&bdist) |*m| m.deinit();
    for (0..ngroups) |g| {
        const base = g * 4;
        const m = @min(4, nr - base);
        var ggoal: u32 = 0;
        for (base..base + m) |i| ggoal |= @as(u32, shel_idx[i]) << gshift[i];
        var bq: std.ArrayList(u32) = .empty;
        defer bq.deinit(alloc);
        try bdist[g].put(ggoal, 0);
        try bq.append(alloc, ggoal);
        var bh: usize = 0;
        while (bh < bq.items.len) {
            const t = bq.items[bh];
            bh += 1;
            const d = (bdist[g].get(t) orelse unreachable) + 1;
            for (0..4) |dir| {
                var opts: [4][2]u16 = undefined;
                var nopt: [4]u8 = undefined;
                for (0..m) |j| {
                    const i = base + j;
                    const p: u32 = (t >> gshift[i]) & gmask[i];
                    nopt[j] = predcnt[i][dir][@intCast(p)];
                    opts[j][0] = predv[i][dir][@intCast(p)][0];
                    opts[j][1] = predv[i][dir][@intCast(p)][1];
                }
                var combo: usize = 0;
                while (combo < (@as(usize, 1) << @intCast(m))) : (combo += 1) {
                    var ns_: u32 = 0;
                    var ok = true;
                    for (0..m) |j| {
                        const bit = (combo >> @as(u6, @intCast(j))) & 1;
                        if (bit >= nopt[j]) {
                            ok = false;
                            break;
                        }
                        const i = base + j;
                        ns_ |= @as(u32, opts[j][bit]) << gshift[i];
                    }
                    if (ok and !bdist[g].contains(ns_)) {
                        try bdist[g].put(ns_, d);
                        try bq.append(alloc, ns_);
                    }
                }
            }
        }
    }

    const HEntry = struct { f: u64, g: u32, st: u64 };
    var heap: std.ArrayList(HEntry) = .empty;
    defer heap.deinit(alloc);
    var gbest = std.AutoHashMap(u64, u32).init(alloc);
    defer gbest.deinit();

    const Context = struct {
        nr: usize,
        shift: *[MAX_ROBOTS]u6,
        mask: *[MAX_ROBOTS]u64,
        gshift: *[MAX_ROBOTS]u5,
        gmask: *[MAX_ROBOTS]u32,
        grp: *[MAX_ROBOTS]u8,
        ngroups: usize,
        bdist: *[MAX_GROUPS]std.AutoHashMap(u32, u32),
        trans: *[MAX_ROBOTS][4][MAX_BOX_CELLS]u16,

        fn step(self: @This(), st: u64, dir: usize) u64 {
            var s: u64 = 0;
            for (0..self.nr) |i| {
                const p = (st >> self.shift[i]) & self.mask[i];
                s |= @as(u64, self.trans[i][dir][@intCast(p)]) << self.shift[i];
            }
            return s;
        }

        fn hval(self: @This(), st: u64) ?u32 {
            var best: u32 = 0;
            for (0..self.ngroups) |g| {
                const base = g * 4;
                const m = @min(4, self.nr - base);
                var sub: u32 = 0;
                for (base..base + m) |i| {
                    sub |= @as(u32, @intCast((st >> self.shift[i]) & self.mask[i])) << self.gshift[i];
                }
                const d = self.bdist[g].get(sub) orelse return null;
                if (d > best) best = d;
            }
            return best;
        }
    };
    const ctx = Context{
        .nr = nr,
        .shift = &shift,
        .mask = &mask,
        .gshift = &gshift,
        .gmask = &gmask,
        .grp = &grp,
        .ngroups = ngroups,
        .bdist = &bdist,
        .trans = &trans,
    };

    try gbest.put(start_state, 0);
    try heap.append(alloc, .{ .f = ctx.hval(start_state) orelse return error.NoSolution, .g = 0, .st = start_state });
    var expanded: usize = 0;
    while (heap.items.len > 0) {
        // pop min (f, then deeper g)
        const e = heap.items[0];
        heap.items[0] = heap.items[heap.items.len - 1];
        heap.items.len -= 1;
        var i: usize = 0;
        while (true) {
            const l = 2 * i + 1;
            const r = 2 * i + 2;
            var best = i;
            if (l < heap.items.len) {
                const better = heap.items[l].f < heap.items[best].f or
                    (heap.items[l].f == heap.items[best].f and heap.items[l].g > heap.items[best].g);
                if (better) best = l;
            }
            if (r < heap.items.len) {
                const better = heap.items[r].f < heap.items[best].f or
                    (heap.items[r].f == heap.items[best].f and heap.items[r].g > heap.items[best].g);
                if (better) best = r;
            }
            if (best == i) break;
            std.mem.swap(HEntry, &heap.items[i], &heap.items[best]);
            i = best;
        }
        if (e.st == goal_state) {
            if (verbose) {
                print("region {d}: {d} robots, broadcast {d} (astar, {d} expanded)\n", .{ region, nr, e.g, expanded });
            }
            return e.g;
        }
        if (e.g > gbest.get(e.st) orelse continue) continue;
        expanded += 1;
        for (0..4) |dir| {
            const s = ctx.step(e.st, dir);
            const ng = e.g + 1;
            if (ng < gbest.get(s) orelse std.math.maxInt(u32)) {
                try gbest.put(s, ng);
                if (ctx.hval(s)) |hv| {
                    // push with sift-up
                    try heap.append(alloc, .{ .f = @as(u64, ng) + hv, .g = ng, .st = s });
                    var j = heap.items.len - 1;
                    while (j > 0) {
                        const parent = (j - 1) / 2;
                        const better = heap.items[j].f < heap.items[parent].f or
                            (heap.items[j].f == heap.items[parent].f and heap.items[j].g > heap.items[parent].g);
                        if (!better) break;
                        std.mem.swap(HEntry, &heap.items[j], &heap.items[parent]);
                        j = parent;
                    }
                }
            }
        }
    }
    return error.NoSolution;
}

test "day 10 region examples" {
    const region1 =
        \\###################
        \\#@#...#@....#@....#
        \\#.#.#.#.###.#.#####
        \\#...#.#.#.#.#.#...#
        \\#.#####.#.#.#.#.#.#
        \\#....S#...#S#...#S#
        \\###################
    ;
    try std.testing.expectEqual(@as(u64, 28), solve(region1, false));
    const region2 =
        \\#########################
        \\#@..#.#@....#@..#.#@....#
        \\#.###.#.#####.#.#.#####.#
        \\#.....#.#...#.#.#.#.#...#
        \\#####.#.#.###.###.#.#.###
        \\#....S#....S#....S#....S#
        \\#########################
    ;
    try std.testing.expectEqual(@as(u64, 36), solve(region2, false));
    const region3 =
        \\#########################
        \\#@..#...#@....#.#@......#
        \\#.#.#.#.#.#####.#.#.#####
        \\#.#...#.#.#.....#.#.....#
        \\#.#######.#.###.#.#####.#
        \\#...#...#.#...#.#.#...#.#
        \\#.#.#.###.###.#.#.###.#.#
        \\#.#....S#.....#S#...#..S#
        \\#########################
    ;
    try std.testing.expectEqual(@as(u64, 48), solve(region3, false));
}

test "day 10 full example" {
    const input =
        \\###################
        \\#@#...#@....#@....#
        \\#.#.#.#.###.#.#####
        \\#...#.#.#.#.#.#...#
        \\#.#####.#.#.#.#.#.#
        \\#....S#...#S#...#S#
        \\###################
        \\
        \\#########################
        \\#@..#.#@....#@..#.#@....#
        \\#.###.#.#####.#.#.#####.#
        \\#.....#.#...#.#.#.#.#...#
        \\#####.#.#.###.###.#.#.###
        \\#....S#....S#....S#....S#
        \\#########################
        \\
        \\#########################
        \\#@..#...#@....#.#@......#
        \\#.#.#.#.#.#####.#.#.#####
        \\#.#...#.#.#.....#.#.....#
        \\#.#######.#.###.#.#####.#
        \\#...#...#.#...#.#.#...#.#
        \\#.#.#.###.###.#.#.###.#.#
        \\#.#....S#.....#S#...#..S#
        \\#########################
    ;
    try std.testing.expectEqual(@as(u64, 48384), solve(input, false));
}

test "day 10 broadcast region examples" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const region1 =
        \\###################
        \\#@#...#@....#@....#
        \\#.#.#.#.###.#.#####
        \\#...#.#.#.#.#.#...#
        \\#.#####.#.#.#.#.#.#
        \\#....S#...#S#...#S#
        \\###################
    ;
    try std.testing.expectEqual(@as(u64, 21), try solve2(arena.allocator(), region1, false));
    const region2 =
        \\#########################
        \\#@..#.#@....#@..#.#@....#
        \\#.###.#.#####.#.#.#####.#
        \\#.....#.#...#.#.#.#.#...#
        \\#####.#.#.###.###.#.#.###
        \\#....S#....S#....S#....S#
        \\#########################
    ;
    try std.testing.expectEqual(@as(u64, 16), try solve2(arena.allocator(), region2, false));
    const region3 =
        \\#########################
        \\#@..#...#@....#.#@......#
        \\#.#.#.#.#.#####.#.#.#####
        \\#.#...#.#.#.....#.#.....#
        \\#.#######.#.###.#.#####.#
        \\#...#...#.#...#.#.#...#.#
        \\#.#.#.###.###.#.#.###.#.#
        \\#.#....S#.....#S#...#..S#
        \\#########################
    ;
    try std.testing.expectEqual(@as(u64, 34), try solve2(arena.allocator(), region3, false));
}

test "day 10 broadcast full example" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const input =
        \\###################
        \\#@#...#@....#@....#
        \\#.#.#.#.###.#.#####
        \\#...#.#.#.#.#.#...#
        \\#.#####.#.#.#.#.#.#
        \\#....S#...#S#...#S#
        \\###################
        \\
        \\#########################
        \\#@..#.#@....#@..#.#@....#
        \\#.###.#.#####.#.#.#####.#
        \\#.....#.#...#.#.#.#.#...#
        \\#####.#.#.###.###.#.#.###
        \\#....S#....S#....S#....S#
        \\#########################
        \\
        \\#########################
        \\#@..#...#@....#.#@......#
        \\#.#.#.#.#.#####.#.#.#####
        \\#.#...#.#.#.....#.#.....#
        \\#.#######.#.###.#.#####.#
        \\#...#...#.#...#.#.#...#.#
        \\#.#.#.###.###.#.#.###.#.#
        \\#.#....S#.....#S#...#..S#
        \\#########################
    ;
    try std.testing.expectEqual(@as(u64, 11424), try solve2(arena.allocator(), input, false));
}

test "day 10 broadcast comb (A* path)" {
    // Six vertical corridors of growing depth: every robot slides down under
    // D, the deepest needs 7, and sheltered robots are blocked from leaving
    // downward. Exercises the >5-robot A* branch (groups of four).
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const comb =
        \\#############
        \\#@#@#@#@#@#@#
        \\#.#.#.#.#.#.#
        \\#S#.#.#.#.#.#
        \\###S#.#.#.#.#
        \\#####S#.#.#.#
        \\#######S#.#.#
        \\#########S#.#
        \\###########S#
        \\#############
    ;
    try std.testing.expectEqual(@as(u64, 7), try solve2(arena.allocator(), comb, false));
}

test "day 10 input" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectEqual(@as(u64, 39510761472), solve(data, false));
    try std.testing.expectEqual(@as(u64, 951962700), try solve2(arena.allocator(), data, false));
}

// Generated from template/template.zig.
// Run `zig build generate` to update.
// Only unmodified days will be updated.
