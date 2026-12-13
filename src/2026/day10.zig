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
const MAX_GROUPS = MAX_ROBOTS; // worst case: every robot its own group
const GROUP_CAP = 64 * 1024; // max per-group product (backward BFS table size)
const FLAT_CAP = 64 * 1024 * 1024; // max full-product size for the flat g-best array
const INF32: u32 = std.math.maxInt(u32);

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

    // A* over the product state with an exact group heuristic. Robots are
    // partitioned into consecutive groups (up to four robots, group product
    // capped) whose backward BFS gives the exact remaining word length for
    // that subset; the max over groups is an admissible, consistent estimate
    // of the remaining word length. All distance tables are flat
    // mixed-radix-indexed arrays (component-local cell index per robot) —
    // no hashing, no per-node allocation.
    var predcnt: [MAX_ROBOTS][4][MAX_BOX_CELLS]u8 = undefined;
    var predv: [MAX_ROBOTS][4][MAX_BOX_CELLS][2]u16 = undefined;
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

    // Group partition: consecutive robots while <= 4 per group and the group
    // product stays under GROUP_CAP (keeps the backward BFS tiny). A single
    // robot always fits (components are <= MAX_BOX_CELLS <= GROUP_CAP).
    var gbase: [MAX_GROUPS]usize = undefined;
    var gsize: [MAX_GROUPS]u8 = undefined;
    var gstride: [MAX_ROBOTS]u32 = undefined;
    var gprod: [MAX_GROUPS]u64 = undefined;
    var ngroups: usize = 0;
    {
        var i: usize = 0;
        while (i < nr) {
            const base = i;
            var prod: u64 = 1;
            while (i < nr and i - base < 4) {
                const p2 = prod * nc[box_comp[i]];
                if (p2 > GROUP_CAP) break;
                prod = p2;
                i += 1;
            }
            gbase[ngroups] = base;
            gsize[ngroups] = @intCast(i - base);
            var s: u64 = 1;
            for (base..i) |ii| {
                gstride[ii] = @intCast(s);
                s *= nc[box_comp[ii]];
            }
            gprod[ngroups] = s;
            ngroups += 1;
        }
    }

    // Backward BFS per group: exact word length from every sub-state of the
    // group's robots to their goals, stored in a flat array.
    var bdist: [MAX_GROUPS][]u32 = undefined;
    defer for (0..ngroups) |g| alloc.free(bdist[g]);
    for (0..ngroups) |g| {
        const base = gbase[g];
        const m: usize = gsize[g];
        const size: usize = @intCast(gprod[g]);
        bdist[g] = try alloc.alloc(u32, size);
        @memset(bdist[g], INF32);
        const bq = try alloc.alloc(u32, size);
        defer alloc.free(bq);
        var ggoal: u32 = 0;
        for (base..base + m) |i| ggoal += @as(u32, shel_idx[i]) * gstride[i];
        bdist[g][ggoal] = 0;
        bq[0] = ggoal;
        var bh: usize = 0;
        var bt: usize = 1;
        while (bh < bt) {
            const t = bq[bh];
            bh += 1;
            const d = bdist[g][t] + 1;
            var ps: [4]u16 = undefined;
            var tmp: u32 = t;
            for (base..base + m) |i| {
                ps[i - base] = @intCast(tmp % nc[box_comp[i]]);
                tmp /= nc[box_comp[i]];
            }
            for (0..4) |dir| {
                const total: usize = @as(usize, 1) << @as(u6, @intCast(m));
                var combo: usize = 0;
                while (combo < total) : (combo += 1) {
                    var nflat: u32 = 0;
                    var ok = true;
                    for (0..m) |j| {
                        const i = base + j;
                        const bit = (combo >> @as(u6, @intCast(j))) & 1;
                        const cnt = predcnt[i][dir][ps[j]];
                        if (bit >= cnt) {
                            ok = false;
                            break;
                        }
                        const np = predv[i][dir][ps[j]][bit];
                        nflat += @as(u32, np) * gstride[i];
                    }
                    if (ok and bdist[g][nflat] == INF32) {
                        bdist[g][nflat] = d;
                        bq[bt] = nflat;
                        bt += 1;
                    }
                }
            }
        }
    }

    // g-best: flat array over the full product when it fits, hash map otherwise
    // (regions with many robots have an astronomically large product).
    var stride: [MAX_ROBOTS]u64 = undefined;
    var space: u64 = 1;
    for (0..nr) |i| {
        stride[i] = space;
        space *= nc[box_comp[i]];
    }
    var gflat: ?[]u32 = null;
    var ghash = std.AutoHashMap(u64, u32).init(alloc);
    defer ghash.deinit();
    if (space <= FLAT_CAP) {
        gflat = try alloc.alloc(u32, @intCast(space));
        @memset(gflat.?, INF32);
    }

    const Ctx = struct {
        nr: usize,
        shift: *const [MAX_ROBOTS]u6,
        mask: *const [MAX_ROBOTS]u64,
        stride: *const [MAX_ROBOTS]u64,
        trans: *const [MAX_ROBOTS][4][MAX_BOX_CELLS]u16,
        gbase: *const [MAX_GROUPS]usize,
        gsize: *const [MAX_GROUPS]u8,
        gstride: *const [MAX_ROBOTS]u32,
        ngroups: usize,
        bdist: *const [MAX_GROUPS][]u32,

        fn flatIdx(self: @This(), st: u64) u64 {
            var acc: u64 = 0;
            for (0..self.nr) |i| acc += ((st >> self.shift[i]) & self.mask[i]) * self.stride[i];
            return acc;
        }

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
                const base = self.gbase[g];
                const m: usize = self.gsize[g];
                var acc: u32 = 0;
                for (base..base + m) |i| {
                    acc += @as(u32, @intCast((st >> self.shift[i]) & self.mask[i])) * self.gstride[i];
                }
                const d = self.bdist[g][acc];
                if (d == INF32) return null;
                if (d > best) best = d;
            }
            return best;
        }
    };
    const ctx = Ctx{
        .nr = nr,
        .shift = &shift,
        .mask = &mask,
        .stride = &stride,
        .trans = &trans,
        .gbase = &gbase,
        .gsize = &gsize,
        .gstride = &gstride,
        .ngroups = ngroups,
        .bdist = &bdist,
    };

    // Bucket priority queue (Dial): edge weights are 1 and h is consistent,
    // so f = g + h is non-decreasing along pops — O(1) pushes, no sift.
    const BE = struct { st: u64, g: u32 };
    var buckets: std.ArrayList(std.ArrayList(BE)) = .empty;
    defer {
        for (buckets.items) |*bl| bl.deinit(alloc);
        buckets.deinit(alloc);
    }
    var expanded: usize = 0;

    const h0 = ctx.hval(start_state) orelse return error.NoSolution;
    if (gflat) |gf| {
        gf[@intCast(ctx.flatIdx(start_state))] = 0;
    } else {
        try ghash.put(start_state, 0);
    }
    while (buckets.items.len <= h0) try buckets.append(alloc, .empty);
    try buckets.items[h0].append(alloc, .{ .st = start_state, .g = 0 });

    var fcur: u64 = 0;
    while (fcur < buckets.items.len) {
        while (buckets.items[@intCast(fcur)].items.len > 0) {
            const bl = &buckets.items[@intCast(fcur)];
            const e = bl.items[bl.items.len - 1];
            bl.items.len -= 1;
            if (e.st == goal_state) {
                if (verbose) {
                    print("region {d}: {d} robots, broadcast {d} (astar, {d} expanded)\n", .{ region, nr, e.g, expanded });
                }
                return e.g;
            }
            // stale entries (superseded by a better g) are skipped
            if (gflat) |gf| {
                if (e.g > gf[@intCast(ctx.flatIdx(e.st))]) continue;
            } else if (e.g > ghash.get(e.st) orelse continue) {
                continue;
            }
            expanded += 1;
            for (0..4) |dir| {
                const s = ctx.step(e.st, dir);
                const ng = e.g + 1;
                const sidx = ctx.flatIdx(s);
                const better = if (gflat) |gf|
                    ng < gf[@intCast(sidx)]
                else
                    ng < (ghash.get(s) orelse std.math.maxInt(u32));
                if (better) {
                    if (gflat) |gf| {
                        gf[@intCast(sidx)] = ng;
                    } else {
                        try ghash.put(s, ng);
                    }
                    if (ctx.hval(s)) |hv| {
                        const f = @as(u64, ng) + hv;
                        while (buckets.items.len <= f) try buckets.append(alloc, .empty);
                        try buckets.items[@intCast(f)].append(alloc, .{ .st = s, .g = ng });
                    }
                }
            }
        }
        fcur += 1;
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
