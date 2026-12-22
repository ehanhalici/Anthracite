#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
#include "foundation/saturating.hats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/glyph/run/glyph_run_types.sats"

(* Each run slot is installed once; a second install replaces (and disposes) the old run and reports false. *)
fn install(slot: &FontSpanSlot >> _, run: FontNativeRun):<1> bool =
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

fn measure(slot: !FontSpanSlot):<1> FontRunExtent =
    case+ slot of
    | None_vt() => @{status = FontRunGraph(), xAdvance = 0, yAdvance = 0}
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

fn check(slot: !FontSpanSlot, f: !Font):<1> FontRunChecked =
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

fun cluster_interior{n,i,c:nat | i + n <= c; c <= SZ_MAX} .<n>. (
    left: int(n),
    flags: !BufN(c),
    i: int(i)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val () = bufn_set(flags, i, 0)
    in
        cluster_interior(left - 1, flags, i + 1)
    end

(* The cluster [a,b] is inside the source (a < b <= L): the advance word at b and the interior flags a+1..b-1 are
   proven inside the L+1 offsets. *)
fn cluster_add{c,d,L,a,b:nat | L + 1 <= c; c <= SZ_MAX; 4 * L + 4 <= d; a < b; b <= L}(
    v: GlyphView,
    flags: !BufN(c),
    advances: !BufN(d),
    length: int(L),
    a: int(a),
    b: int(b)
):<1> void = let
    val old = bufn_get32(advances, b)
    (* clamp: a negative glyph advance adds no width to the cluster sum *)
    (* clamp: a cluster sum past the int range stops at its end (saturating.hats) *)
    val () = bufn_set32(advances, b, saturating_sum(old, max(0, v.position.xAdvance)))
in
    cluster_interior(b - a - 1, flags, a + 1)
end

fn least{L,e:int}(length: int(L), e: int(e)):<> [m:int | m <= L; m <= e] int(m) =
    if length < e then length else e

(* The cluster start and end of a glyph are natural by the type of the glyph record; the end is cut at the source
   length, and an empty or inverted cluster adds nothing. *)
fn cluster_advance{c,d,L:nat | L + 1 <= c; c <= SZ_MAX; 4 * L + 4 <= d}(
    v: GlyphView,
    flags: !BufN(c),
    advances: !BufN(d),
    length: int(L)
):<1> void = let
    val a = v.core.sourceStart
    val b = least(length, v.core.sourceEnd)
in
    if b <= a then
        ()
    else
        cluster_add(v, flags, advances, length, a, b)
end

fun advances_walk{c,d,L,n:nat | L + 1 <= c; c <= SZ_MAX; 4 * L + 4 <= d} .<n>. (
    left: int(n),
    p: !GlyphPositioned(1),
    node: GlyphLinkId,
    flags: !BufN(c),
    advances: !BufN(d),
    length: int(L)
):<1> void =
    if left = 0 then
        ()
    else let
        val v = glyph_position_query(p, node)
        val () = cluster_advance(v, flags, advances, length)
    in
        advances_walk(left - 1, p, v.links.next, flags, advances, length)
    end

fn advances_slot{c,d,L:nat | L + 1 <= c; c <= SZ_MAX; 4 * L + 4 <= d}(
    slot: !FontSpanSlot,
    flags: !BufN(c),
    advances: !BufN(d),
    length: int(L)
):<1> void =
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
