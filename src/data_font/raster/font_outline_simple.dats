#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "core_render/gl.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"

#define FONT_MAX_POINTS 3000
#define FONT_OUTLINE_INITIAL_POINTS 3200

(* Decoding simple TrueType contours. *)
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_math.sats"
staload "data_font/raster/private/font_outline_simple.sats"

(* The glyph's bytes end at e: a cursor p stays at or below it, so a read that needs bytes past e
   is refused (ok=false, the cursor where it stopped) and the glyph is rejected, never read. *)
typedef CursorOf(e:int) = [q:nat | q <= e] @{
    ok = bool,
    at = int(q)
}

fun cursor_stop{e,p:nat | p <= e}(e: int(e), p: int(p)): CursorOf(e) = @{ok = false, at = p}

fun cursor_at{e,p:nat | p <= e}(e: int(e), p: int(p)): CursorOf(e) = @{ok = true, at = p}

fun reject_glyph(reason: string): void =
    println!("event=font_outline_simple status=rejected reason=", reason, " fallback=empty_glyph")

(* Counted scans: left is the number of iterations still to run, the plain
   cursors advance in step with it. The glyph owns the end words eb .. eb+ncont-1 and
   the point words base .. base+np-1, both proven below the table capacities.
   The end words lie in the bytes p .. p+2*left (proven by the caller); last is the last end read. *)
typedef EndsOf(e:int) = [q,v:nat | q <= e; v <= 65535] @{
    at = int(q),
    last = int(v)
}

fun read_ends_walk
    {k,i,eb,nc,n,p,e,l:nat |
        i + k <= nc;
        eb + nc <= CONTOUR_CAP;
        p + 2 * k <= e;
        e <= n;
        l <= 65535
    }
    .<k>.
(
    left: int(k),
    f: !Font,
    n: int(n),
    e: int(e),
    i: int(i),
    nc: int(nc),
    p: int(p),
    base: int,
    eb: int(eb),
    last: int(l)
): EndsOf(e) =
    if left = 0 then
        @{at = p, last = last}
    else let
        val word = file_u16_at(f, n, p)
        val () = end_set(f, eb + i, iadd(base, word))
    in
        read_ends_walk(left - 1, f, n, e, i + 1, nc, p + 2, base, eb, word)
    end

fun flag_put{l,k,i,np,base:nat | i + k + l <= np; base + np <= POINT_LIMIT} .<l>. (
    left: int(l),
    f: !Font,
    k: int(k),
    i: int(i),
    np: int(np),
    base: int(base),
    flg: int
): void =
    if left = 0 then
        ()
    else let
        val () = set_fl(f, base + i + k, flg)
    in
        flag_put(left - 1, f, k + 1, i, np, base, flg)
    end

(* One flag byte repeats rep >= 1 times; the step is a proven positive amount
   that stays within the np points, so n - i decreases. *)
fun step_of{i,n,r:nat | i < n; r >= 1}(
    i: int(i),
    np: int(n),
    rep: int(r)
): [s:int | s >= 1; s <= n - i] int(s) = if i + rep > np then np - i else rep

(* The flag run of the points i .. np: a flag byte, and a repeat count when its repeat bit is set. *)
fun flag_run{i,n,base,sz,p,e:nat | i <= n; base + n <= POINT_LIMIT; p <= e; e <= sz} .<n-i>. (
    f: !Font,
    sz: int(sz),
    e: int(e),
    i: int(i),
    np: int(n),
    p: int(p),
    base: int(base)
): CursorOf(e) =
    if i >= np then
        cursor_at(e, p)
    else if p >= e then
        cursor_stop(e, p)
    else let
        val flg = file_u8_at(f, sz, p)
    in
        if bit(flg, 8) = 1 then (
            if p + 1 >= e then
                cursor_stop(e, p)
            else let
                val step = step_of(i, np, file_u8_at(f, sz, p + 1) + 1)
                val () = flag_put(step, f, 0, i, np, base, flg)
            in
                flag_run(f, sz, e, i + step, np, p + 2, base)
            end
        ) else let
            val step = step_of(i, np, 1)
            val () = flag_put(step, f, 0, i, np, base, flg)
        in
            flag_run(f, sz, e, i + step, np, p + 1, base)
        end
    end

(* One coordinate: a byte (short, signed by the same bit), nothing (same as the last) or a word.
   The cursor is refused when the bytes it needs are not left in the glyph. *)
typedef DeltaOf(e:int) = [q:nat | q <= e] @{
    ok = bool,
    delta = int,
    at = int(q)
}

fun coord_delta{sz,p,e:nat | p <= e; e <= sz}(
    f: !Font,
    sz: int(sz),
    e: int(e),
    p: int(p),
    short: int,
    same: int
): DeltaOf(e) =
    if short = 1 then (
        if p >= e then
            @{ok = false, delta = 0, at = p}
        else let
            val byte = file_u8_at(f, sz, p)
        in
            @{ok = true, delta = (if same = 1 then byte else 0 - byte), at = p + 1}
        end
    ) else if same = 1 then
        @{ok = true, delta = 0, at = p}
    else if e - p < 2 then
        @{ok = false, delta = 0, at = p}
    else
        @{ok = true, delta = file_i16_at(f, sz, p), at = p + 2}

fun xs_loop_walk
    {k,i,np,base,sz,p,e:nat | i + k <= np; base + np <= POINT_LIMIT; p <= e; e <= sz}
    .<k>.
(
    left: int(k),
    f: !Font,
    sz: int(sz),
    e: int(e),
    i: int(i),
    np: int(np),
    p: int(p),
    x: int,
    base: int(base)
): CursorOf(e) =
    if left = 0 then
        cursor_at(e, p)
    else let
        val flg = pt_on(f, base + i)
        val d = coord_delta(f, sz, e, p, bit(flg, 2), bit(flg, 16))
    in
        if d.ok then let
            val () = set_x(f, base + i, iadd(x, d.delta))
        in
            xs_loop_walk(left - 1, f, sz, e, i + 1, np, d.at, iadd(x, d.delta), base)
        end else
            cursor_stop(e, d.at)
    end

fun ys_loop_walk
    {k,i,np,base,sz,p,e:nat | i + k <= np; base + np <= POINT_LIMIT; p <= e; e <= sz}
    .<k>.
(
    left: int(k),
    f: !Font,
    sz: int(sz),
    e: int(e),
    i: int(i),
    np: int(np),
    p: int(p),
    y: int,
    base: int(base),
    dx: double,
    dy: double,
    xx: double,
    yy: double,
    xy: double,
    yx: double
): CursorOf(e) =
    if left = 0 then
        cursor_at(e, p)
    else let
        val flg = pt_on(f, base + i)
        val d = coord_delta(f, sz, e, p, bit(flg, 4), bit(flg, 32))
    in
        if d.ok then let
            val rx = pt_x(f, base + i)
            val ry = iadd(y, d.delta)
            val nx = iround(xx * n_i2d(rx) + xy * n_i2d(ry) + dx)
            val ny = iround(yx * n_i2d(rx) + yy * n_i2d(ry) + dy)
            val () = pt_set(f, base + i, nx, ny, bit(flg, 1))
        in
            ys_loop_walk(left - 1, f, sz, e, i + 1, np, d.at, ry, base, dx, dy, xx, yy, xy, yx)
        end else
            cursor_stop(e, d.at)
    end

(* The points of the glyph: its flags, then the x and the y coordinates, each in the bytes left. *)
fun decode_points{np,base,sz,p,e:nat | base + np <= POINT_LIMIT; p <= e; e <= sz}(
    f: !Font,
    sz: int(sz),
    e: int(e),
    p2: int(p),
    base: int(base),
    np: int(np),
    dx: double,
    dy: double,
    xx: double,
    yy: double,
    xy: double,
    yx: double
): bool = let
    val c1 = flag_run(f, sz, e, 0, np, p2, base)
in
    if not(c1.ok) then
        false
    else let
        val c2 = xs_loop_walk(np, f, sz, e, 0, np, c1.at, 0, base)
    in
        if not(c2.ok) then
            false
        else let
            val c3 = ys_loop_walk(np, f, sz, e, 0, np, c2.at, 0, base, dx, dy, xx, yy, xy, yx)
        in
            c3.ok
        end
    end
end

(* The last contour end fixes the glyph's point count (it is a 16-bit word, so the count is
   at least one): one check that it is at most 3000 points below the 3200-point limit, otherwise
   the glyph is rejected untouched. *)
fun decode_run
    {eb,nc,base,sz,p,e,last:nat |
        eb + nc <= CONTOUR_CAP;
        nc >= 1;
        base <= POINT_LIMIT;
        p <= e;
        e <= sz;
        last <= 65535
    }
(
    f: !Font,
    sz: int(sz),
    e: int(e),
    p1: int(p),
    base: int(base),
    eb: int(eb),
    nc: int(nc),
    last: int(last),
    dx: double,
    dy: double,
    xx: double,
    yy: double,
    xy: double,
    yx: double
): void =
    if e - p1 < 2 then
        reject_glyph("truncated_instruction_length")
    else let
        val ninstr = file_u16_at(f, sz, p1)
        val np = last + 1
    in
        if ninstr > e - (p1 + 2) then
            reject_glyph("truncated_instructions")
        else if np > FONT_MAX_POINTS then
            reject_glyph("too_many_points")
        else if base + np >= FONT_OUTLINE_INITIAL_POINTS then
            reject_glyph("point_table_full")
        else if decode_points(f, sz, e, p1 + 2 + ninstr, base, np, dx, dy, xx, yy, xy, yx) then let
            val () = font_set_contour_count(f, eb + nc)
        in
            font_set_point_count(f, base + np)
        end else
            reject_glyph("truncated_coordinates")
    end

implement decode_simple(f, n, o, l, ncont, dx, dy, xx, yy, xy, yx) = let
    val base = font_get_point_count(f)
    val eb = font_get_contour_count(f)
in
    if eb + ncont > 512 then
        reject_glyph("too_many_contours")
    else if l - 10 < 2 * ncont then
        reject_glyph("truncated_end_points")
    else let
        val ends = read_ends_walk(ncont, f, n, o + l, 0, ncont, o + 10, base, eb, 0)
    in
        decode_run(f, n, o + l, ends.at, base, eb, ncont, ends.last, dx, dy, xx, yy, xy, yx)
    end
end
