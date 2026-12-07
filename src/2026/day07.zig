const std = @import("std");

const data = @embedFile("data/day07.txt");

const MAX_RULES = 1024;
const MAX_NAMES = 1024;

// Exact rational, canonically reduced with den > 0. i128 headroom keeps
// elimination fill-in safe; final coordinates are small.
const Frac = struct {
    num: i128,
    den: i128,

    fn int(v: i64) Frac {
        return .{ .num = v, .den = 1 };
    }

    fn canon(f: Frac) Frac {
        var num = f.num;
        var den = f.den;
        if (den < 0) {
            num = -num;
            den = -den;
        }
        const g = gcd(@abs(num), @abs(den));
        if (g > 1) {
            const gi: i128 = @intCast(g);
            num = @divExact(num, gi);
            den = @divExact(den, gi);
        }
        return .{ .num = num, .den = den };
    }

    fn add(f: Frac, g: Frac) Frac {
        return (Frac{ .num = f.num * g.den + g.num * f.den, .den = f.den * g.den }).canon();
    }

    fn sub(f: Frac, g: Frac) Frac {
        return (Frac{ .num = f.num * g.den - g.num * f.den, .den = f.den * g.den }).canon();
    }

    fn mul(f: Frac, g: Frac) Frac {
        return (Frac{ .num = f.num * g.num, .den = f.den * g.den }).canon();
    }

    fn div(f: Frac, g: Frac) Frac {
        return f.mul(.{ .num = g.den, .den = g.num });
    }

    fn eq(f: Frac, g: Frac) bool {
        return f.num == g.num and f.den == g.den;
    }

    fn neg(f: Frac) Frac {
        return (Frac{ .num = -f.num, .den = f.den }).canon();
    }

    fn isZero(f: Frac) bool {
        return f.num == 0;
    }
};

fn gcd(a: u128, b: u128) u128 {
    var x = a;
    var y = b;
    while (y != 0) {
        const t = x % y;
        x = y;
        y = t;
    }
    return x;
}

const Term = struct { col: u16, coef: Frac };

fn mkTerm(col: u16, coef: Frac) Term {
    return .{ .col = col, .coef = coef };
}

const Eq = struct {
    terms: [3]Term,
    nterms: usize,
    rx: Frac,
    ry: Frac,
};

const System = struct {
    names: [MAX_NAMES][]const u8 = undefined,
    nnames: usize = 0,
    eqs: [MAX_RULES]Eq = undefined,
    neqs: usize = 0,

    fn intern(self: *System, s: []const u8) u16 {
        for (self.names[0..self.nnames], 0..) |nm, i| {
            if (std.mem.eql(u8, nm, s)) return @intCast(i);
        }
        self.names[self.nnames] = s;
        self.nnames += 1;
        return @intCast(self.nnames - 1);
    }

    fn parseInt(s: []const u8) i64 {
        return std.fmt.parseInt(i64, s, 10) catch unreachable;
    }

    // Combine same-column terms and drop zeros (handles self-referencing
    // rules such as `A is +0,+0 from A`).
    fn addEq(self: *System, raw: [3]Term, n: usize, rx: Frac, ry: Frac) void {
        var terms: [3]Term = undefined;
        var k: usize = 0;
        for (raw[0..n]) |t| {
            var merged = false;
            for (terms[0..k]) |*u| {
                if (u.col == t.col) {
                    u.coef = u.coef.add(t.coef);
                    merged = true;
                    break;
                }
            }
            if (!merged) {
                terms[k] = t;
                k += 1;
            }
        }
        var final: [3]Term = undefined;
        var m: usize = 0;
        for (terms[0..k]) |t| {
            if (!t.coef.isZero()) {
                final[m] = t;
                m += 1;
            }
        }
        self.eqs[self.neqs] = .{ .terms = final, .nterms = m, .rx = rx, .ry = ry };
        self.neqs += 1;
    }

    fn parse(self: *System, text: []const u8) void {
        var it = std.mem.splitScalar(u8, text, '\n');
        while (it.next()) |line_raw| {
            const line = std.mem.trim(u8, line_raw, "\r ");
            if (line.len == 0) continue;
            const is_pos = std.mem.indexOf(u8, line, " is ").?;
            const name = self.intern(line[0..is_pos]);
            const rest = line[is_pos + 4 ..];
            if (std.mem.startsWith(u8, rest, "at ")) {
                const comma = std.mem.indexOfScalar(u8, rest, ',').?;
                self.addEq(
                    .{ mkTerm(name, Frac.int(1)), mkTerm(0, Frac.int(0)), mkTerm(0, Frac.int(0)) },
                    1,
                    Frac.int(parseInt(rest[3..comma])),
                    Frac.int(parseInt(rest[comma + 1 ..])),
                );
            } else if (std.mem.indexOf(u8, rest, " from ")) |fpos| {
                const pair = rest[0..fpos];
                const comma = std.mem.indexOfScalar(u8, pair, ',').?;
                const ref = self.intern(rest[fpos + 6 ..]);
                self.addEq(
                    .{ mkTerm(name, Frac.int(1)), mkTerm(ref, Frac.int(-1)), mkTerm(0, Frac.int(0)) },
                    2,
                    Frac.int(parseInt(pair[0..comma])),
                    Frac.int(parseInt(pair[comma + 1 ..])),
                );
            } else { // "between A and B"
                const a_pos = std.mem.indexOf(u8, rest, " and ").?;
                const a = self.intern(rest[8..a_pos]);
                const b = self.intern(rest[a_pos + 5 ..]);
                self.addEq(
                    .{ mkTerm(name, Frac.int(2)), mkTerm(a, Frac.int(-1)), mkTerm(b, Frac.int(-1)) },
                    3,
                    Frac.int(0),
                    Frac.int(0),
                );
            }
        }
    }
};

const NO_ROW = std.math.maxInt(u32);

const Row = struct {
    entries: std.ArrayList(Term),
    rhs: Frac,
};

// Sparse rational Gauss-Jordan elimination over one axis. Returns per-name
// values; a name is null unless the system pins it uniquely (its pivot row
// involves no free columns).
fn solveAxis(alloc: std.mem.Allocator, sys: *const System, axis: u2) ![]?Frac {
    var rows = try alloc.alloc(Row, sys.neqs);
    for (sys.eqs[0..sys.neqs], 0..) |eq, i| {
        var entries: std.ArrayList(Term) = .empty;
        try entries.appendSlice(alloc, eq.terms[0..eq.nterms]);
        rows[i] = .{ .entries = entries, .rhs = if (axis == 0) eq.rx else eq.ry };
    }
    var colrows = try alloc.alloc(std.ArrayList(u32), sys.nnames);
    for (colrows) |*l| l.* = .empty;
    for (rows, 0..) |row, ri| {
        for (row.entries.items) |e| {
            try colrows[e.col].append(alloc, @intCast(ri));
        }
    }
    const pivot_row_of = try alloc.alloc(u32, sys.nnames);
    @memset(pivot_row_of, NO_ROW);
    const used = try alloc.alloc(bool, sys.neqs);
    @memset(used, false);

    for (0..sys.nnames) |col| {
        // sparsest unused row still containing col
        var pri: u32 = NO_ROW;
        var best: usize = std.math.maxInt(usize);
        for (colrows[col].items) |ri| {
            if (used[ri]) continue;
            const row = &rows[ri];
            var f: ?Frac = null;
            for (row.entries.items) |e| {
                if (e.col == col) {
                    f = e.coef;
                    break;
                }
            }
            if (f == null) continue;
            if (row.entries.items.len < best) {
                best = row.entries.items.len;
                pri = ri;
            }
        }
        if (pri == NO_ROW) continue; // free column
        used[pri] = true;
        pivot_row_of[col] = @intCast(pri);

        // normalize the pivot row
        var pv = Frac.int(1);
        for (rows[pri].entries.items) |e| {
            if (e.col == col) {
                pv = e.coef;
                break;
            }
        }
        if (!pv.eq(Frac.int(1))) {
            for (rows[pri].entries.items) |*e| e.coef = e.coef.div(pv);
            rows[pri].rhs = rows[pri].rhs.div(pv);
        }

        // eliminate col from every other row containing it
        for (colrows[col].items) |ri| {
            if (ri == pri) continue;
            const row = &rows[ri];
            var f: ?Frac = null;
            for (row.entries.items) |e| {
                if (e.col == col) {
                    f = e.coef;
                    break;
                }
            }
            const ff = f orelse continue;
            for (rows[pri].entries.items) |pe| {
                try rowSub(alloc, colrows, row, ri, pe.col, pe.coef.mul(ff));
            }
            row.rhs = row.rhs.sub(ff.mul(rows[pri].rhs));
        }
    }

    for (rows, 0..) |row, ri| {
        if (!used[ri] and (row.entries.items.len > 0 or !row.rhs.isZero())) {
            unreachable; // inconsistent instruction set
        }
    }

    const vals = try alloc.alloc(?Frac, sys.nnames);
    @memset(vals, null);
    for (0..sys.nnames) |col| {
        const ri = pivot_row_of[col];
        if (ri == NO_ROW) continue;
        const row = rows[ri];
        var determined = true;
        for (row.entries.items) |e| {
            if (!e.coef.isZero() and pivot_row_of[e.col] == NO_ROW) {
                determined = false;
                break;
            }
        }
        if (determined) vals[col] = row.rhs;
    }
    return vals;
}

// row[col] -= sub, updating the column index for fill-in.
fn rowSub(
    alloc: std.mem.Allocator,
    colrows: []std.ArrayList(u32),
    row: *Row,
    ri: u32,
    col: u16,
    sub: Frac,
) !void {
    for (row.entries.items, 0..) |e, i| {
        if (e.col == col) {
            row.entries.items[i].coef = e.coef.sub(sub);
            if (row.entries.items[i].coef.isZero()) {
                _ = row.entries.orderedRemove(i);
            }
            return;
        }
    }
    try row.entries.append(alloc, .{ .col = col, .coef = sub.neg() });
    try colrows[col].append(alloc, ri);
}

fn coordsOf(sys: *const System, vx: []const ?Frac, vy: []const ?Frac, name: []const u8) ![2]Frac {
    const idx: usize = blk: {
        for (sys.names[0..sys.nnames], 0..) |nm, i| {
            if (std.mem.eql(u8, nm, name)) break :blk i;
        }
        return error.UnknownName;
    };
    const x = vx[idx] orelse return error.Undetermined;
    const y = vy[idx] orelse return error.Undetermined;
    return .{ x, y };
}

// Every equation whose names are all determined must hold exactly.
fn verify(sys: *const System, vx: []const ?Frac, vy: []const ?Frac) usize {
    var bad: usize = 0;
    for (sys.eqs[0..sys.neqs]) |eq| {
        var all = true;
        for (eq.terms[0..eq.nterms]) |t| {
            if (vx[t.col] == null or vy[t.col] == null) all = false;
        }
        if (!all) continue;
        var sx = Frac.int(0);
        var sy = Frac.int(0);
        for (eq.terms[0..eq.nterms]) |t| {
            sx = sx.add(t.coef.mul(vx[t.col].?));
            sy = sy.add(t.coef.mul(vy[t.col].?));
        }
        if (!sx.eq(eq.rx) or !sy.eq(eq.ry)) bad += 1;
    }
    return bad;
}

fn solveBoth(alloc: std.mem.Allocator, text: []const u8) !struct { sys: System, vx: []?Frac, vy: []?Frac } {
    var sys = System{};
    sys.parse(text);
    const vx = try solveAxis(alloc, &sys, 0);
    const vy = try solveAxis(alloc, &sys, 1);
    if (verify(&sys, vx, vy) != 0) unreachable;
    return .{ .sys = sys, .vx = vx, .vy = vy };
}

pub fn main() !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const res = try solveBoth(arena.allocator(), data);
    const shovel = try coordsOf(&res.sys, res.vx, res.vy, "SHOVEL");
    const x = try coordsOf(&res.sys, res.vx, res.vy, "X");
    if (shovel[0].den != 1 or shovel[1].den != 1) unreachable;
    if (x[0].den != 1 or x[1].den != 1) unreachable;
    print("part 1: {d},{d}\n", .{ @as(i64, @intCast(shovel[0].num)), @as(i64, @intCast(shovel[1].num)) });
    print("part 2: {d},{d}\n", .{ @as(i64, @intCast(x[0].num)), @as(i64, @intCast(x[1].num)) });
    var determined: usize = 0;
    for (res.vx, res.vy) |a, b| {
        if (a != null and b != null) determined += 1;
    }
    print("input: {d} rules, {d} names, {d} determined\n", .{ res.sys.neqs, res.sys.nnames, determined });
}

test "day 7 example" {
    const example =
        \\A is at 10606,13707
        \\B is +17,-161 from A
        \\C is -91,+60 from D
        \\E is at 10379,13888
        \\G is +0,-0 from H
        \\SHOVEL is between F and C
        \\F is at 9960,13817
        \\D is between E and B
    ;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const res = try solveBoth(arena.allocator(), example);
    const shovel = try coordsOf(&res.sys, res.vx, res.vy, "SHOVEL");
    try std.testing.expectEqual(@as(i128, 10185), shovel[0].num);
    try std.testing.expectEqual(@as(i128, 13797), shovel[1].num);
}

test "day 7 midpoint cycle needs elimination" {
    // V = (A+B)/2, A = (V+C)/2, B = (V+D)/2 forces V = (C+D)/2 = (5,2):
    // propagation alone (even solving backwards) can never fire here.
    const example =
        \\C is at 0,0
        \\D is at 10,4
        \\V is between A and B
        \\A is between V and C
        \\B is between V and D
    ;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const res = try solveBoth(arena.allocator(), example);
    const v = try coordsOf(&res.sys, res.vx, res.vy, "V");
    try std.testing.expectEqual(Frac{ .num = 5, .den = 1 }, v[0]);
    try std.testing.expectEqual(Frac{ .num = 2, .den = 1 }, v[1]);
    const a = try coordsOf(&res.sys, res.vx, res.vy, "A");
    try std.testing.expectEqual(Frac{ .num = 5, .den = 2 }, a[0]); // fractional midpoint
    try std.testing.expectEqual(Frac{ .num = 1, .den = 1 }, a[1]);
}

// Useful stdlib functions
const print = std.debug.print;

// Generated from template/template.zig.
// Run `zig build generate` to update.
// Only unmodified days will be updated.
