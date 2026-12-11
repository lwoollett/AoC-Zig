const std = @import("std");

const data = @embedFile("data/day11.txt");

const print = std.debug.print;

const Cond = struct {
    less: bool, // true: run iff acc < y; false: run iff acc > y
    y: i64,
};

const Instr = struct {
    add: bool, // true: acc += imm; false: acc = imm - acc
    imm: i64,
    cond: ?Cond = null,
};

// Line shapes:
//   acc = acc + X
//   acc = X - acc
//   ... optionally followed by " if acc < Y" / " if acc > Y"
fn parseInstr(line: []const u8) Instr {
    var s = line;
    var cond: ?Cond = null;
    if (std.mem.indexOf(u8, s, " if ")) |i| {
        const c = s[i + 4 ..]; // "acc < Y" or "acc > Y"
        const y = std.fmt.parseInt(i64, c[6..], 10) catch unreachable;
        cond = .{ .less = c[4] == '<', .y = y };
        s = s[0..i];
    }
    const rest = s[6..]; // after "acc = "
    if (rest[0] == 'a') {
        // "acc + X"
        const x = std.fmt.parseInt(i64, rest[6..], 10) catch unreachable;
        return .{ .add = true, .imm = x, .cond = cond };
    } else {
        // "X - acc" (X may be negative, so locate the spaced separator)
        const i = std.mem.indexOf(u8, rest, " - ").?;
        const x = std.fmt.parseInt(i64, rest[0..i], 10) catch unreachable;
        return .{ .add = false, .imm = x, .cond = cond };
    }
}

fn parseProgram(text: []const u8, out: []Instr) usize {
    var n: usize = 0;
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |line_raw| {
        const line = std.mem.trim(u8, line_raw, " \r");
        if (line.len == 0) continue;
        out[n] = parseInstr(line);
        n += 1;
    }
    return n;
}

fn run(instrs: []const Instr, start: i64) i64 {
    var acc = start;
    for (instrs) |ins| {
        if (ins.cond) |c| {
            const ok = if (c.less) acc < c.y else acc > c.y;
            if (!ok) continue;
        }
        if (ins.add) {
            acc += ins.imm;
        } else {
            acc = ins.imm - acc;
        }
    }
    return acc;
}

// Part 2: the software is the inverse map — a location ID is the initial
// accumulator, the final value is the item number. Count every integer whose
// final value is 2026. Work backwards over closed integer intervals: start
// from {2026} and take preimages instruction by instruction. Each step maps a
// finite union of intervals to another finite union (affine shifts and
// reflections preserve intervals; a conditional splits into the transformed
// set clamped to the condition half-line plus the identity set clamped to its
// complement).
const Iv = [2]i64; // closed interval [a, b]

fn lessThan(_: void, a: Iv, b: Iv) bool {
    return a[0] < b[0];
}

// Sort by start and merge overlapping or integer-adjacent intervals in place.
fn normalize(items: []Iv) usize {
    if (items.len == 0) return 0;
    std.mem.sort(Iv, items, {}, lessThan);
    var out: usize = 0;
    var cur = items[0];
    for (items[1..]) |iv| {
        if (iv[0] <= cur[1] + 1) {
            if (iv[1] > cur[1]) cur[1] = iv[1];
        } else {
            items[out] = cur;
            out += 1;
            cur = iv;
        }
    }
    items[out] = cur;
    return out + 1;
}

// Clamp to the condition region C (acc < y -> (-inf, y-1]; acc > y -> [y+1, inf)).
fn clampCond(iv: *Iv, c: Cond) void {
    if (c.less) {
        if (iv[1] > c.y - 1) iv[1] = c.y - 1;
    } else {
        if (iv[0] < c.y + 1) iv[0] = c.y + 1;
    }
}

// Clamp to the complement of C (acc < y -> [y, inf); acc > y -> (-inf, y]).
fn clampNotCond(iv: *Iv, c: Cond) void {
    if (c.less) {
        if (iv[0] < c.y) iv[0] = c.y;
    } else {
        if (iv[1] > c.y) iv[1] = c.y;
    }
}

fn solve2(alloc: std.mem.Allocator, instrs: []const Instr) !u64 {
    var S: std.ArrayList(Iv) = .empty;
    defer S.deinit(alloc);
    var R: std.ArrayList(Iv) = .empty;
    defer R.deinit(alloc);
    try S.append(alloc, .{ 2026, 2026 });

    var i = instrs.len;
    while (i > 0) {
        i -= 1;
        const ins = instrs[i];
        R.clearRetainingCapacity();
        // Preimage of S under the instruction's map: shift for acc += imm,
        // reflection for acc = imm - acc.
        for (S.items) |iv| {
            var t: Iv = if (ins.add)
                .{ iv[0] - ins.imm, iv[1] - ins.imm }
            else
                .{ ins.imm - iv[1], ins.imm - iv[0] };
            if (ins.cond) |c| clampCond(&t, c);
            if (t[0] <= t[1]) try R.append(alloc, t);
        }
        // Conditional: values that skip the instruction pass through as-is.
        if (ins.cond) |c| {
            for (S.items) |iv| {
                var t = iv;
                clampNotCond(&t, c);
                if (t[0] <= t[1]) try R.append(alloc, t);
            }
        }
        const n = normalize(R.items);
        std.mem.swap(std.ArrayList(Iv), &S, &R);
        S.shrinkRetainingCapacity(n);
    }

    var total: i64 = 0;
    for (S.items) |iv| total += iv[1] - iv[0] + 1;
    return @intCast(total);
}

pub fn main() !void {
    var instrs: [512]Instr = undefined;
    const n = parseProgram(data, &instrs);
    print("instructions: {d}\n", .{n});
    print("part 1: {d}\n", .{run(instrs[0..n], 2026)});
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    print("part 2: {d}\n", .{try solve2(arena.allocator(), instrs[0..n])});
}

test "day 11 example" {
    const prog =
        "acc = acc + 48 if acc < 460\n" ++
        "acc = 1538 - acc\n" ++
        "acc = 2109 - acc if acc > 1055\n" ++
        "acc = acc + 513\n" ++
        "acc = acc + -8 if acc > 1554\n" ++
        "acc = 3937 - acc\n" ++
        "acc = 4773 - acc if acc > 2385\n" ++
        "acc = acc + 1 if acc > 2380\n" ++
        "acc = 4765 - acc if acc < 2382\n" ++
        "acc = acc + -1 if acc < 2384\n" ++
        "acc = 4769 - acc if acc < 2385\n" ++
        "acc = acc + -359\n";
    var instrs: [12]Instr = undefined;
    const n = parseProgram(prog, &instrs);
    try std.testing.expectEqual(@as(usize, 12), n);
    try std.testing.expectEqual(@as(i64, 3545), run(instrs[0..n], 2026));

    // Part 2 example: the 40 location IDs listed in the puzzle. Enumerate the
    // computed interval set and compare against the expected values, also
    // re-checking each one forward through the program.
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const expected = [_]i64{ 412, 415, 416, 421, 422, 423, 424, 429, 430, 433, 438, 441, 442, 447, 448, 449, 450, 455, 456, 459, 460, 463, 464, 469, 470, 471, 472, 477, 478, 481, 486, 489, 490, 495, 496, 497, 498, 503, 504, 507 };
    var count: usize = 0;
    for (expected) |v| {
        try std.testing.expectEqual(@as(i64, 2026), run(instrs[0..n], v));
        count += 1;
    }
    try std.testing.expectEqual(@as(usize, 40), count);
    try std.testing.expectEqual(@as(u64, 40), try solve2(arena.allocator(), instrs[0..n]));
}

test "day 11 input" {
    var instrs: [512]Instr = undefined;
    const n = parseProgram(data, &instrs);
    try std.testing.expectEqual(@as(usize, 171), n);
    try std.testing.expectEqual(@as(i64, 9104620), run(instrs[0..n], 2026));
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectEqual(@as(u64, 165945186121400), try solve2(arena.allocator(), instrs[0..n]));
}

// Generated from template/template.zig.
// Run `zig build generate` to update.
// Only unmodified days will be updated.
