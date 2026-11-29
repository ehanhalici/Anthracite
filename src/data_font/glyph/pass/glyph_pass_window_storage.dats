#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/glyph/pass/glyph_pass_window_types.sats"
staload "data_font/glyph/pass/glyph_pass_window_work.sats"
staload "data_font/glyph/pass/glyph_pass_window.sats"

implement glyph_window_make(limits) = let
    val total =
        g0int2int_int_llint(limits.back)
            + g0int2int_int_llint(limits.input)
            + g0int2int_int_llint(limits.look)
in
    if ilt(limits.back, 0) orelse ilt(limits.input, 1) orelse ilt(limits.look, 0) then
        WindowRejected(WindowReference())
    else if total > g0int2int_int_llint(idiv(GLYPH_ALLOCATION_BYTES_LIMIT, 8)) then
        WindowRejected(WindowCapacity())
    else let
        val count = airlock_int(airlock_i32(total))
    in
        if count >= 1 then let
            val glyphs = bufn_make(4 * count)
            and nodes = bufn_make(4 * count)
        in
            WindowAllocated(GlyphContextWindow(glyphs, nodes, limits, count))
        end else
            WindowRejected(WindowReference())
    end
end

implement glyph_window_dispose(w) = let
    val+ ~GlyphContextWindow(glyphs, nodes, limits, count) = w
in
    bufn_free(glyphs);
    bufn_free(nodes)
end

implement glyph_window_status_valid(status) =
    case+ status of
    | WindowReady() => true
    | WindowSkipped() => false
    | WindowDomain() => false
    | WindowReference() => false
    | WindowCapacity() => false

implement glyph_window_write(s, node, glyphs, nodes, index) = let
    val core = glyph_storage_core(s, node)
    val () = bufn_set32(glyphs, index, core.glyph)
in
    bufn_set32(nodes, index, node)
end

fun swap{c,i,j:nat | 4 * i + 4 <= c; 4 * j + 4 <= c}(b: !BufN(c), a: int(i), c: int(j)): void = let
    val first = bufn_get32(b, a)
    and second = bufn_get32(b, c)
in
    bufn_set32(b, a, second);
    bufn_set32(b, c, first)
end

(* Two cursors walk towards each other over the k filled slots (4*k <= c). *)
fun reverse{c:nat}{i,j:int | 0 <= i; i <= j + 1; 4 * j + 4 <= c} .<j+1-i>. (
    glyphs: !BufN(c),
    nodes: !BufN(c),
    index: int(i),
    last: int(j)
): void =
    if index < last then let
        val () = swap(glyphs, index, last)
        and () = swap(nodes, index, last)
    in
        reverse(glyphs, nodes, index + 1, last - 1)
    end else
        ()

fun flip{c,k:nat | 4 * k <= c}(glyphs: !BufN(c), nodes: !BufN(c), count: int(k)): void =
    if count = 0 then
        ()
    else
        reverse(glyphs, nodes, 0, count - 1)

implement glyph_window_reverse(glyphs, nodes, count) = let
    val k = airlock_int(count)
in
    if k < 0 then
        false
    else if 4 * k <= bufn_capacity(glyphs) then let
        val () = flip(glyphs, nodes, k)
    in
        true
    end else
        false
end
