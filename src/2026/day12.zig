const std = @import("std");

const data = @embedFile("data/day12.txt");

const print = std.debug.print;

// The workshop is a fractal maze: the whole grid is room T expanded 8 times
// recursively (19^9 rooms per side) and then deployed mundanely (19^10 cells
// per side) — far too large to materialize. Instead of cells we track only
// "ports": every room has one opening on each outer wall (all centered), so
// every block at every scale has its wall openings at rows/cols ≡ 9 (mod 19).
// A block's boundary ports connect to adjacent blocks at the matching index.
//
// BD[b][R] = shortest paths between boundary ports of a level-b block of room
// type R (level 1 = one mundane room; the root is level 10 = 8 expansions +
// the initial recursive deployment + mundane). BD[b+1][R] is computed by
// Dijkstra over the 19x19 child blocks of rec(R), whose internal distances
// come from BD[b]. Empirically (and provably, since a port with no finite
// BD entry cannot route anywhere and never appears on a useful path) the
// tables stay extremely sparse: only the center port of each wall survives,
// so each level costs microseconds. Part 1 is the min L->R entry of the root.

const MAX_ROOMS = 40;
const MAX_N = 19;
const MAX_LEVELS = 12;
const MAX_ENTRIES = 512; // entries per (level, type): 12 observed
const MAX_ALIVE = 16; // alive ports per (type, wall): 1 observed
const MAX_NODES = MAX_N * MAX_N * 4 * MAX_ALIVE;
const MAX_EDGES = 131072;
const INF: u64 = std.math.maxInt(u64);

// Wall order: 0=L, 1=R, 2=T, 3=B.
const Entry = struct { w1: u8, p1: u64, w2: u8, p2: u64, cost: u64 };

const Rooms = struct {
    count: usize = 0,
    n: usize = 0,
    names: [MAX_ROOMS]u8 = undefined,
    rec: [MAX_ROOMS][MAX_N][MAX_N]u8 = undefined,
    mund: [MAX_ROOMS][MAX_N][MAX_N]u8 = undefined,
    index: [256]i16 = @splat(-1),

    fn idx(self: *const Rooms, ch: u8) usize {
        return @intCast(self.index[ch]);
    }
};

var rooms: Rooms = .{};
var BD: [MAX_LEVELS][MAX_ROOMS][MAX_ENTRIES]Entry = undefined;
var BD_count: [MAX_LEVELS][MAX_ROOMS]usize = undefined;

fn flushRoom(name: u8, rec: *const [MAX_N][MAX_N]u8, mund: *const [MAX_N][MAX_N]u8) void {
    rooms.names[rooms.count] = name;
    rooms.rec[rooms.count] = rec.*;
    rooms.mund[rooms.count] = mund.*;
    rooms.index[name] = @intCast(rooms.count);
    rooms.count += 1;
}

fn parseRooms(text: []const u8) void {
    rooms = .{};
    const State = enum { expect_header, in_rec, in_mund };
    var state: State = .expect_header;
    var name: u8 = 0;
    var rec_rows: usize = 0;
    var mund_rows: usize = 0;
    var rec: [MAX_N][MAX_N]u8 = undefined;
    var mund: [MAX_N][MAX_N]u8 = undefined;
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |line_raw| {
        const line = std.mem.trim(u8, line_raw, " \r");
        if (line.len == 0) continue;
        if (std.mem.startsWith(u8, line, "Room \"") and line.len == 9 and line[7] == '"' and line[8] == ':') {
            if (state == .in_mund) flushRoom(name, &rec, &mund);
            name = line[6];
            rec_rows = 0;
            mund_rows = 0;
            state = .in_rec;
            continue;
        }
        switch (state) {
            .in_rec => {
                if (rec_rows == 0) rooms.n = line.len;
                std.debug.assert(line.len == rooms.n and line.len <= MAX_N);
                @memcpy(rec[rec_rows][0..line.len], line);
                rec_rows += 1;
                if (rec_rows == rooms.n) state = .in_mund;
            },
            .in_mund => {
                std.debug.assert(line.len == rooms.n);
                @memcpy(mund[mund_rows][0..line.len], line);
                mund_rows += 1;
                if (mund_rows == rooms.n) {
                    flushRoom(name, &rec, &mund);
                    state = .expect_header;
                }
            },
            .expect_header => unreachable,
        }
    }
    if (state == .in_mund) flushRoom(name, &rec, &mund);
    for (0..rooms.count) |r| {
        for (0..rooms.n) |a| for (0..rooms.n) |e| {
            std.debug.assert(rooms.index[rooms.rec[r][a][e]] >= 0);
        };
        for (0..rooms.n) |a| for (0..rooms.n) |e| {
            const c = rooms.mund[r][a][e];
            std.debug.assert(c == '#' or c == '.');
        };
    }
}

// Per-room 4x4 door-to-door BFS distances (walls L,R,T,B).
fn roomMats(r: usize, mat: *[4][4]u64) void {
    const n = rooms.n;
    const mund = rooms.mund[r];
    var doors: [4][2]usize = undefined;
    var seen: [4]bool = .{ false, false, false, false };
    for (mund, 0..) |row, ri| {
        if (row[0] == '.') {
            doors[0] = .{ ri, 0 };
            seen[0] = true;
        }
        if (row[n - 1] == '.') {
            doors[1] = .{ ri, n - 1 };
            seen[1] = true;
        }
    }
    for (0..n) |ci| {
        if (mund[0][ci] == '.') {
            doors[2] = .{ 0, ci };
            seen[2] = true;
        }
        if (mund[n - 1][ci] == '.') {
            doors[3] = .{ n - 1, ci };
            seen[3] = true;
        }
    }
    for (seen) |f| std.debug.assert(f); // exactly one opening per outer wall
    for (0..4) |s| {
        var room_dist: [MAX_N][MAX_N]i32 = @splat(@splat(-1));
        room_dist[doors[s][0]][doors[s][1]] = 0;
        var queue: [MAX_N * MAX_N]usize = undefined;
        var qh: usize = 0;
        var qt: usize = 0;
        queue[qt] = doors[s][0] * MAX_N + doors[s][1];
        qt += 1;
        while (qh < qt) {
            const c = queue[qh];
            qh += 1;
            const cr = c / MAX_N;
            const cc = c % MAX_N;
            const d = room_dist[cr][cc];
            const dirs = [4][2]i32{ .{ 0, 1 }, .{ 0, -1 }, .{ 1, 0 }, .{ -1, 0 } };
            for (dirs) |dr| {
                const nr = @as(i32, @intCast(cr)) + dr[0];
                const nc = @as(i32, @intCast(cc)) + dr[1];
                if (nr < 0 or nc < 0 or nr >= @as(i32, @intCast(n)) or nc >= @as(i32, @intCast(n))) continue;
                const ri: usize = @intCast(nr);
                const ci: usize = @intCast(nc);
                if (mund[ri][ci] != '.' or room_dist[ri][ci] >= 0) continue;
                room_dist[ri][ci] = d + 1;
                queue[qt] = ri * MAX_N + ci;
                qt += 1;
            }
        }
        for (0..4) |t| {
            const dv = room_dist[doors[t][0]][doors[t][1]];
            mat[s][t] = if (dv >= 0) @intCast(dv) else INF;
        }
    }
}

// ---- scratch for the level builder ----
var child: [MAX_N][MAX_N]usize = undefined;
var alive_p: [MAX_N][MAX_N][4][MAX_ALIVE]u64 = undefined;
var alive_cnt: [MAX_N][MAX_N][4]usize = undefined;
var nid: [MAX_N][MAX_N][4][MAX_ALIVE]u32 = undefined;
var n_nodes: usize = 0;
var adj_head: [MAX_NODES]i32 = undefined;
var adj_next: [MAX_EDGES]i32 = undefined;
var adj_to: [MAX_EDGES]u32 = undefined;
var adj_cost: [MAX_EDGES]u64 = undefined;
var e_cnt: usize = 0;
var src_w: [4 * MAX_N * MAX_ALIVE]u8 = undefined;
var src_P: [4 * MAX_N * MAX_ALIVE]u64 = undefined;
var src_node: [4 * MAX_N * MAX_ALIVE]u32 = undefined;
var src_cnt: usize = 0;
var dist: [MAX_NODES]u64 = undefined;
var heap: [MAX_NODES + MAX_EDGES]struct { d: u64, v: u32 } = undefined;

fn addEdge(u: u32, v: u32, c: u64) void {
    adj_to[e_cnt] = v;
    adj_cost[e_cnt] = c;
    adj_next[e_cnt] = adj_head[u];
    adj_head[u] = @intCast(e_cnt);
    e_cnt += 1;
    adj_to[e_cnt] = u;
    adj_cost[e_cnt] = c;
    adj_next[e_cnt] = adj_head[v];
    adj_head[v] = @intCast(e_cnt);
    e_cnt += 1;
}

fn aliveSlot(a: usize, e: usize, w: usize, p: u64) ?usize {
    for (0..alive_cnt[a][e][w]) |k| {
        if (alive_p[a][e][w][k] == p) return k;
    }
    return null;
}

fn buildLevel(b: usize) void {
    const n = rooms.n;
    var pp: u64 = 1;
    var k = b - 1;
    while (k > 0) : (k -= 1) pp *= n; // child ports per wall = n^(b-1)
    for (0..rooms.count) |R| {
        for (0..n) |a| for (0..n) |e| {
            child[a][e] = rooms.idx(rooms.rec[R][a][e]);
            for (0..4) |w| alive_cnt[a][e][w] = 0;
        };
        // collect alive ports per child (deduplicated)
        for (0..n) |a| for (0..n) |e| {
            const ch = child[a][e];
            for (BD[b][ch][0..BD_count[b][ch]]) |en| {
                const pairs = [2]struct { w: u8, p: u64 }{ .{ .w = en.w1, .p = en.p1 }, .{ .w = en.w2, .p = en.p2 } };
                for (pairs) |pr| {
                    const w: usize = pr.w;
                    if (aliveSlot(a, e, w, pr.p) == null) {
                        alive_p[a][e][w][alive_cnt[a][e][w]] = pr.p;
                        alive_cnt[a][e][w] += 1;
                        std.debug.assert(alive_cnt[a][e][w] <= MAX_ALIVE);
                    }
                }
            }
        };
        // node ids
        n_nodes = 0;
        for (0..n) |a| for (0..n) |e| for (0..4) |w| for (0..alive_cnt[a][e][w]) |s| {
            nid[a][e][w][s] = @intCast(n_nodes);
            n_nodes += 1;
        };
        // edges
        e_cnt = 0;
        @memset(adj_head[0..n_nodes], -1);
        for (0..n) |a| for (0..n) |e| {
            const ch = child[a][e];
            for (BD[b][ch][0..BD_count[b][ch]]) |en| {
                const s1 = aliveSlot(a, e, en.w1, en.p1).?;
                const s2 = aliveSlot(a, e, en.w2, en.p2).?;
                addEdge(nid[a][e][en.w1][s1], nid[a][e][en.w2][s2], en.cost);
            }
            // horizontal connections: (a,e).R port p <-> (a,e+1).L port p
            if (e + 1 < n) {
                for (0..alive_cnt[a][e][1]) |s| {
                    const p = alive_p[a][e][1][s];
                    if (aliveSlot(a, e + 1, 0, p)) |s2| {
                        addEdge(nid[a][e][1][s], nid[a][e + 1][0][s2], 1);
                    }
                }
            }
            // vertical connections: (a,e).B port p <-> (a+1,e).T port p
            if (a + 1 < n) {
                for (0..alive_cnt[a][e][3]) |s| {
                    const p = alive_p[a][e][3][s];
                    if (aliveSlot(a + 1, e, 2, p)) |s2| {
                        addEdge(nid[a][e][3][s], nid[a + 1][e][2][s2], 1);
                    }
                }
            }
        };
        std.debug.assert(e_cnt <= MAX_EDGES);
        // block ports: level-(b+1) port P = child_index*pp + child-local port
        src_cnt = 0;
        for (0..n) |a| {
            for (0..alive_cnt[a][0][0]) |s| {
                src_w[src_cnt] = 0;
                src_P[src_cnt] = @as(u64, a) * pp + alive_p[a][0][0][s];
                src_node[src_cnt] = nid[a][0][0][s];
                src_cnt += 1;
            }
            for (0..alive_cnt[a][n - 1][1]) |s| {
                src_w[src_cnt] = 1;
                src_P[src_cnt] = @as(u64, a) * pp + alive_p[a][n - 1][1][s];
                src_node[src_cnt] = nid[a][n - 1][1][s];
                src_cnt += 1;
            }
        }
        for (0..n) |e| {
            for (0..alive_cnt[0][e][2]) |s| {
                src_w[src_cnt] = 2;
                src_P[src_cnt] = @as(u64, e) * pp + alive_p[0][e][2][s];
                src_node[src_cnt] = nid[0][e][2][s];
                src_cnt += 1;
            }
            for (0..alive_cnt[n - 1][e][3]) |s| {
                src_w[src_cnt] = 3;
                src_P[src_cnt] = @as(u64, e) * pp + alive_p[n - 1][e][3][s];
                src_node[src_cnt] = nid[n - 1][e][3][s];
                src_cnt += 1;
            }
        }
        // Dijkstra from every block port
        var cnt: usize = 0;
        for (0..src_cnt) |s| {
            @memset(dist[0..n_nodes], INF);
            dist[src_node[s]] = 0;
            var hn: usize = 1;
            heap[0] = .{ .d = 0, .v = src_node[s] };
            while (hn > 0) {
                // pop min
                var i: usize = 0;
                const top = heap[0];
                hn -= 1;
                heap[0] = heap[hn];
                while (true) {
                    const l = 2 * i + 1;
                    const r = 2 * i + 2;
                    var m = i;
                    if (l < hn and heap[l].d < heap[m].d) m = l;
                    if (r < hn and heap[r].d < heap[m].d) m = r;
                    if (m == i) break;
                    const tmp = heap[m];
                    heap[m] = heap[i];
                    heap[i] = tmp;
                    i = m;
                }
                if (top.d > dist[top.v]) continue;
                var edge = adj_head[top.v];
                while (edge >= 0) {
                    const ei: usize = @intCast(edge);
                    const to = adj_to[ei];
                    const nd = top.d + adj_cost[ei];
                    if (nd < dist[to]) {
                        dist[to] = nd;
                        // push
                        var j = hn;
                        heap[hn] = .{ .d = nd, .v = to };
                        hn += 1;
                        while (j > 0) {
                            const par = (j - 1) / 2;
                            if (heap[par].d <= heap[j].d) break;
                            const t2 = heap[par];
                            heap[par] = heap[j];
                            heap[j] = t2;
                            j = par;
                        }
                        std.debug.assert(hn <= heap.len);
                    }
                    edge = adj_next[ei];
                }
            }
            for (0..src_cnt) |t| {
                if (t == s) continue;
                const d = dist[src_node[t]];
                if (d < INF) {
                    std.debug.assert(cnt < MAX_ENTRIES);
                    BD[b + 1][R][cnt] = .{ .w1 = src_w[s], .p1 = src_P[s], .w2 = src_w[t], .p2 = src_P[t], .cost = d };
                    cnt += 1;
                }
            }
        }
        BD_count[b + 1][R] = cnt;
    }
}

fn solve(text: []const u8, root_level: usize) u64 {
    std.debug.assert(root_level >= 2 and root_level < MAX_LEVELS);
    parseRooms(text);
    for (0..rooms.count) |r| {
        var mat: [4][4]u64 = undefined;
        roomMats(r, &mat);
        var cnt: usize = 0;
        for (0..4) |s| for (0..4) |t| {
            if (s == t) continue;
            if (mat[s][t] != INF) {
                BD[1][r][cnt] = .{ .w1 = @intCast(s), .p1 = 0, .w2 = @intCast(t), .p2 = 0, .cost = mat[s][t] };
                cnt += 1;
            }
        };
        BD_count[1][r] = cnt;
    }
    for (1..root_level) |b| {
        buildLevel(b);
    }
    var ans: u64 = INF;
    const ti = rooms.idx('T');
    for (BD[root_level][ti][0..BD_count[root_level][ti]]) |en| {
        if (en.w1 == 0 and en.w2 == 1 and en.cost < ans) ans = en.cost;
    }
    return ans;
}

pub fn main() !void {
    parseRooms(data);
    print("rooms: {d}, grid {d}x{d}\n", .{ rooms.count, rooms.n, rooms.n });
    print("part 1: {d}\n", .{solve(data, 10)});
    // part 2: no solver — the final-day star gate ("Deliver The Supplies"
    // epilogue button); there is no second puzzle for the event's last day.
    print("part 2: 0\n", .{});
}

const EXAMPLE =
    "Room \"T\":\n" ++
    "\n" ++
    "92tt9\n" ++
    "2929t\n" ++
    "TTt2T\n" ++
    "ttt29\n" ++
    "99t9t\n" ++
    "\n" ++
    "##.##\n" ++
    "##..#\n" ++
    "..#..\n" ++
    "#...#\n" ++
    "##.##\n" ++
    "\n" ++
    "Room \"t\":\n" ++
    "\n" ++
    "t9tt9\n" ++
    "9t2tt\n" ++
    "t9t9t\n" ++
    "tt22t\n" ++
    "9tt29\n" ++
    "\n" ++
    "##.##\n" ++
    "##..#\n" ++
    "..#..\n" ++
    "#..##\n" ++
    "##.##\n" ++
    "\n" ++
    "Room \"9\":\n" ++
    "\n" ++
    "92229\n" ++
    "ttt9t\n" ++
    "t2ttt\n" ++
    "t9t29\n" ++
    "9tt9t\n" ++
    "\n" ++
    "##.##\n" ++
    "###.#\n" ++
    "..#..\n" ++
    "#.###\n" ++
    "##.##\n" ++
    "\n" ++
    "Room \"2\":\n" ++
    "\n" ++
    "92299\n" ++
    "222t2\n" ++
    "222t2\n" ++
    "9t222\n" ++
    "29229\n" ++
    "\n" ++
    "##.##\n" ++
    "#..##\n" ++
    "..#..\n" ++
    "##..#\n" ++
    "##.##\n";

test "day 12 example" {
    // e=0 (root level 2): the puzzle's 25x25 map, fewest steps 40.
    try std.testing.expectEqual(@as(u64, 40), solve(EXAMPLE, 2));
    // e=1, e=2: cross-checked against direct BFS on the materialized grids.
    try std.testing.expectEqual(@as(u64, 222), solve(EXAMPLE, 3));
    try std.testing.expectEqual(@as(u64, 1168), solve(EXAMPLE, 4));
    // e=8: the puzzle's stated example answer for the full 9765625x9765625 map.
    try std.testing.expectEqual(@as(u64, 19472200), solve(EXAMPLE, 10));
}

test "day 12 input" {
    // Levels 2 and 3 were cross-checked in Python against direct BFS on the
    // materialized grids (1212 and 36934); level 10 is the submitted answer.
    try std.testing.expectEqual(@as(u64, 1212), solve(data, 2));
    try std.testing.expectEqual(@as(u64, 36934), solve(data, 3));
    try std.testing.expectEqual(@as(u64, 904690662860112), solve(data, 10));
}

// Generated from template/template.zig.
// Run `zig build generate` to update.
// Only unmodified days will be updated.
