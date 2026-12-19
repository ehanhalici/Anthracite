#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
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
#include "data_font/raster/private/font_outline_offset.hats"

(* The glyph's bytes end at offset e and r is the number of them still unread, so the cursor is
   the offset e - r, always inside the glyph, and a read that needs more bytes than r is refused
   and the glyph is rejected, never read. A scan that stops answers ~1 in place of r. *)
typedef LeftOf(e:int) = [q:int | ~1 <= q; q <= e] int(q)

fn reject_glyph(reason: string):<1> void =
    println!("event=font_outline_simple status=rejected reason=", reason, " fallback=empty_glyph")

(* Counted scans: left is the number of iterations still to run, the plain
   cursors advance in step with it. The glyph owns the end words eb .. eb+ncont-1 and
   the point words base .. base+np-1, both proven below the table capacities.
   The end words lie in the first 2*left of the r bytes unread (proven by the caller); last is the
   last end read. *)
typedef EndsOf(e:int) = [q,v:nat | q <= e; v <= 65535] @{
    left = int(q),
    last = int(v)
}

fun read_ends_walk
    {k,i,eb,nc,n,r,e,l:nat |
        i + k <= nc;
        eb + nc <= CONTOUR_CAP;
        2 * k <= r;
        r <= e;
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
    r: int(r),
    base: PointCount,
    eb: int(eb),
    last: int(l)
):<1> EndsOf(e) =
    if left = 0 then
        @{left = r, last = last}
    else let
        val word = file_u16_at(f, n, e - r)
        val () = end_set(f, eb + i, base + word)
    in
        read_ends_walk(left - 1, f, n, e, i + 1, nc, r - 2, base, eb, word)
    end

fun flag_put{l,k,i,np,base:nat | i + k + l <= np; base + np <= POINT_LIMIT} .<l>. (
    left: int(l),
    f: !Font,
    k: int(k),
    i: int(i),
    np: int(np),
    base: int(base),
    flg: int
):<1> void =
    if left = 0 then
        ()
    else let
        val () = set_fl(f, base + i + k, flg)
    in
        flag_put(left - 1, f, k + 1, i, np, base, flg)
    end

(* One flag byte repeats rep >= 1 times; the step is a proven positive amount
   that stays within the np points, so n - i decreases. *)
fn step_of{i,n,r:nat | i < n; n <= POINT_LIMIT; 1 <= r; r <= 256}(
    i: int(i),
    np: int(n),
    rep: int(r)
):<> [s:int | s >= 1; s <= n - i] int(s) = if i + rep > np then np - i else rep

(* The flag run of the points i .. np: a flag byte, and a repeat count when its repeat bit is set. *)
fun flag_run{i,n,base,sz,r,e:nat | i <= n; base + n <= POINT_LIMIT; r <= e; e <= sz} .<n-i>. (
    f: !Font,
    sz: int(sz),
    e: int(e),
    i: int(i),
    np: int(n),
    r: int(r),
    base: int(base)
):<1> LeftOf(e) =
    if i >= np then
        r
    else if r = 0 then
        ~1
    else let
        val flg = file_u8_at(f, sz, e - r)
    in
        if bit(flg, 8) = 1 then (
            if r < 2 then
                ~1
            else let
                val step = step_of(i, np, file_u8_at(f, sz, e - (r - 1)) + 1)
                val () = flag_put(step, f, 0, i, np, base, flg)
            in
                flag_run(f, sz, e, i + step, np, r - 2, base)
            end
        ) else let
            val step = step_of(i, np, 1)
            val () = flag_put(step, f, 0, i, np, base, flg)
        in
            flag_run(f, sz, e, i + step, np, r - 1, base)
        end
    end

(* One coordinate: a byte (short, signed by the same bit), nothing (same as the last) or a word.
   When the bytes it needs are not left in the glyph it answers ~1 bytes left (and no delta). *)
typedef DeltaOf(e:int) = [d:int | ~32768 <= d; d <= 32767] [q:int | ~1 <= q; q <= e] @{
    delta = int(d),
    left = int(q)
}

(* A byte delta: the byte itself when the same bit is set, else its negation. *)
fn byte_delta{b:nat | b < 256}(byte: int(b), same: int):<> [d:int | ~255 <= d; d <= 255] int(d) =
    if same = 1 then byte else 0 - byte

fn delta_stop{e:nat}(e: int(e)):<> DeltaOf(e) = @{delta = 0, left = ~1}

fn delta_at{e,q:nat | q <= e}(
    e: int(e),
    delta: [d:int | ~32768 <= d; d <= 32767] int(d),
    q: int(q)
):<> DeltaOf(e) = @{delta = delta, left = q}

fn coord_delta{sz,r,e:nat | r <= e; e <= sz}(
    f: !Font,
    sz: int(sz),
    e: int(e),
    r: int(r),
    short: int,
    same: int
):<1> DeltaOf(e) =
    if short = 1 then (
        if r = 0 then
            delta_stop(e)
        else
            delta_at(e, byte_delta(file_u8_at(f, sz, e - r), same), r - 1)
    ) else if same = 1 then
        delta_at(e, 0, r)
    else if r < 2 then
        delta_stop(e)
    else
        delta_at(e, file_i16_at(f, sz, e - r), r - 2)

(* Each coordinate moves the running one by at most 32768, so after i points it is within
   32768 * i of the start (and so far from the limits of an int). *)
fun xs_loop_walk
    {k,i,np,base,sz,r,e,x:int |
        0 <= k;
        0 <= i;
        i + k <= np;
        base + np <= POINT_LIMIT;
        0 <= np;
        0 <= base;
        0 <= r;
        r <= e;
        e <= sz;
        ~(32768 * i) <= x;
        x <= 32768 * i
    }
    .<k>.
(
    left: int(k),
    f: !Font,
    sz: int(sz),
    e: int(e),
    i: int(i),
    np: int(np),
    r: int(r),
    x: int(x),
    base: int(base)
):<1> LeftOf(e) =
    if left = 0 then
        r
    else let
        val flg = pt_on(f, base + i)
        val d = coord_delta(f, sz, e, r, bit(flg, 2), bit(flg, 16))
    in
        if d.left >= 0 then let
            val nx = x + d.delta
            val () = set_x(f, base + i, nx)
        in
            xs_loop_walk(left - 1, f, sz, e, i + 1, np, d.left, nx, base)
        end else
            ~1
    end

fun ys_loop_walk
    {k,i,np,base,sz,r,e,y:int |
        0 <= k;
        0 <= i;
        i + k <= np;
        base + np <= POINT_LIMIT;
        0 <= np;
        0 <= base;
        0 <= r;
        r <= e;
        e <= sz;
        ~(32768 * i) <= y;
        y <= 32768 * i
    }
    .<k>.
(
    left: int(k),
    f: !Font,
    sz: int(sz),
    e: int(e),
    i: int(i),
    np: int(np),
    r: int(r),
    y: int(y),
    base: int(base),
    dx: double,
    dy: double,
    xx: double,
    yy: double,
    xy: double,
    yx: double
):<1> LeftOf(e) =
    if left = 0 then
        r
    else let
        val flg = pt_on(f, base + i)
        val d = coord_delta(f, sz, e, r, bit(flg, 4), bit(flg, 32))
    in
        if d.left >= 0 then let
            val rx = pt_x(f, base + i)
            val ry = y + d.delta
            val nx = iround(xx * n_i2d(rx) + xy * n_i2d(ry) + dx)
            val ny = iround(yx * n_i2d(rx) + yy * n_i2d(ry) + dy)
            val () = pt_set(f, base + i, nx, ny, bit(flg, 1))
        in
            ys_loop_walk(left - 1, f, sz, e, i + 1, np, d.left, ry, base, dx, dy, xx, yy, xy, yx)
        end else
            ~1
    end

(* The points of the glyph: its flags, then the x and the y coordinates, each in the bytes left. *)
fn decode_points{np,base,sz,r,e:nat | base + np <= POINT_LIMIT; r <= e; e <= sz}(
    f: !Font,
    sz: int(sz),
    e: int(e),
    r: int(r),
    base: int(base),
    np: int(np),
    dx: double,
    dy: double,
    xx: double,
    yy: double,
    xy: double,
    yx: double
):<1> bool = let
    val c1 = flag_run(f, sz, e, 0, np, r, base)
in
    if c1 < 0 then
        false
    else let
        val c2 = xs_loop_walk(np, f, sz, e, 0, np, c1, 0, base)
    in
        if c2 < 0 then
            false
        else let
            val c3 = ys_loop_walk(np, f, sz, e, 0, np, c2, 0, base, dx, dy, xx, yy, xy, yx)
        in
            c3 >= 0
        end
    end
end

(* The last contour end fixes the glyph's point count (it is a 16-bit word, so the count is
   at least one): one check that it is at most 3000 points below the 3200-point limit, otherwise
   the glyph is rejected untouched. r1 bytes of the glyph are unread after the end points. *)
fn decode_run
    {eb,nc,base,sz,r,e,last:nat |
        eb + nc <= CONTOUR_CAP;
        nc >= 1;
        base <= POINT_LIMIT;
        r <= e;
        e <= sz;
        last <= 65535
    }
(
    f: !Font,
    sz: int(sz),
    e: int(e),
    r1: int(r),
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
):<1> void =
    if r1 < 2 then
        reject_glyph("truncated_instruction_length")
    else let
        val ninstr = file_u16_at(f, sz, e - r1)
        val np = last + 1
    in
        if ninstr > r1 - 2 then
            reject_glyph("truncated_instructions")
        else if np > FONT_MAX_POINTS then
            reject_glyph("too_many_points")
        else if base + np >= FONT_OUTLINE_INITIAL_POINTS then
            reject_glyph("point_table_full")
        else if decode_points(f, sz, e, (r1 - 2) - ninstr, base, np, dx, dy, xx, yy, xy, yx)
        then let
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
        val e = offset_in(n, o, l)
        val ends = read_ends_walk(ncont, f, n, e, 0, ncont, l - 10, base, eb, 0)
    in
        decode_run(f, n, e, ends.left, base, eb, ncont, ends.last, dx, dy, xx, yy, xy, yx)
    end
end
