#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/run/glyph_run_types.sats"

(* Each run slot is installed once; a second install replaces (and disposes) the old run and reports false. *)
fun install(slot: &FontSpanSlot >> _, run: FontNativeRun): bool =
    case+ slot of
    | ~None_vt() => let
            val () = slot := Some_vt(run)
        in
            true
        end
    | ~Some_vt(old) => let
            val () = font_native_run_dispose(old)
            val () = slot := Some_vt(run)
        in
            false
        end

implement font_span_runs_put(runs, index, run) = let
    val+ @FontSpanRuns(pf, gc | p, n) = runs
    val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(index))
    val fresh = install(!cell, run)
    prval () = pf := restore(at)
    prval () = fold@(runs)
in
    fresh
end

fun measure(slot: !FontSpanSlot): FontRunExtent =
    case+ slot of
    | None_vt() => @{status = FontRunGraph(), xAdvance = 0, yAdvance = 0, drawn = 0}
    | Some_vt(run) => let
            val+ FontNativeRun(positioned, token) = run
        in
            font_run_measure(positioned)
        end

implement font_span_runs_measure(runs, index) = let
    val+ @FontSpanRuns(pf, gc | p, n) = runs
    val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(index))
    val result = measure(!cell)
    prval () = pf := restore(at)
    prval () = fold@(runs)
in
    result
end

fun check(slot: !FontSpanSlot, f: !Font): FontRunStatus =
    case+ slot of
    | None_vt() => FontRunGraph()
    | Some_vt(run) => font_native_run_check(f, run)

implement font_span_runs_check(runs, index, f) = let
    val+ @FontSpanRuns(pf, gc | p, n) = runs
    val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(index))
    val result = check(!cell, f)
    prval () = pf := restore(at)
    prval () = fold@(runs)
in
    result
end

fun draw(
    slot: !FontSpanSlot,
    f: !Font,
    r: !Rend,
    x: double,
    y: double,
    color: uint
): FontRunExtent =
    case+ slot of
    | None_vt() => @{status = FontRunGraph(), xAdvance = 0, yAdvance = 0, drawn = 0}
    | Some_vt(run) => font_draw_native_run(f, r, run, x, y, color)

implement font_span_runs_draw(runs, index, f, r, x, y, color) = let
    val+ @FontSpanRuns(pf, gc | p, n) = runs
    val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(index))
    val result = draw(!cell, f, r, x, y, color)
    prval () = pf := restore(at)
    prval () = fold@(runs)
in
    result
end

fun cluster_interior{n,i,c:nat | i + n <= c; c <= SZ_MAX} .<n>. (
    left: int(n),
    flags: !BufN(c),
    i: int(i)
): void =
    if left = 0 then
        ()
    else let
        val () = bufn_set(flags, i, 0)
    in
        cluster_interior(left - 1, flags, i + 1)
    end

(* The cluster [a,b] is inside the source (a < b <= L): the advance word at b and the interior flags a+1..b-1 are
   proven inside the L+1 offsets. *)
fun cluster_add{c,d,L,a,b:nat | L + 1 <= c; c <= SZ_MAX; 4 * L + 4 <= d; a < b; b <= L}(
    v: GlyphView,
    flags: !BufN(c),
    advances: !BufN(d),
    length: int(L),
    a: int(a),
    b: int(b)
): void = let
    val old = bufn_get32(advances, b)
    (* clamp: a negative glyph advance adds no width to the cluster sum *)
    val sum = g0int2int_int_llint(old) + g0int2int_int_llint(imax(0, v.position.xAdvance))
    val () = bufn_set32(advances, b, airlock_i32(sum))
in
    cluster_interior(b - a - 1, flags, a + 1)
end

fun least{L,e:int}(length: int(L), e: int(e)): [m:int | m <= L; m <= e] int(m) =
    if length < e then length else e

(* The cluster start and end of a glyph are parsed once; the end is cut at the source length. A negative start is
   logged; an empty or inverted cluster adds nothing. *)
fun cluster_advance{c,d,L:nat | L + 1 <= c; c <= SZ_MAX; 4 * L + 4 <= d}(
    v: GlyphView,
    flags: !BufN(c),
    advances: !BufN(d),
    length: int(L)
): void = let
    val a = airlock_int(v.core.sourceStart)
    val b = least(length, airlock_int(v.core.sourceEnd))
in
    if a < 0 then
        println!("event=font_span_advances status=rejected reason=negative_cluster_start")
    else if b <= a then
        ()
    else
        cluster_add(v, flags, advances, length, a, b)
end

fun advances_walk{c,d,L,n:nat | L + 1 <= c; c <= SZ_MAX; 4 * L + 4 <= d} .<n>. (
    left: int(n),
    p: !GlyphPositioned(1),
    node: int,
    flags: !BufN(c),
    advances: !BufN(d),
    length: int(L)
): void =
    if left = 0 then
        ()
    else let
        val v = glyph_position_query(p, node)
        val () = cluster_advance(v, flags, advances, length)
    in
        advances_walk(left - 1, p, v.links.next, flags, advances, length)
    end

fun advances_slot{c,d,L:nat | L + 1 <= c; c <= SZ_MAX; 4 * L + 4 <= d}(
    slot: !FontSpanSlot,
    flags: !BufN(c),
    advances: !BufN(d),
    length: int(L)
): void =
    case+ slot of
    | None_vt() => ()
    | Some_vt(run) => let
            val+ FontNativeRun(p, token) = run
            val meta = glyph_position_meta(p)
            val live = meta.live
        in
            advances_walk(live, p, meta.head, flags, advances, length)
        end

implement font_span_runs_advances(runs, index, flags, advances, length) = let
    val+ @FontSpanRuns(pf, gc | p, n) = runs
    val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(index))
    val () = advances_slot(!cell, flags, advances, length)
    prval () = pf := restore(at)
    prval () = fold@(runs)
in
    ()
end
