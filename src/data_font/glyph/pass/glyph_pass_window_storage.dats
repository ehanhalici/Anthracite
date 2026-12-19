#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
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

(* The slots of the three runs together may take GLYPH_ALLOCATION_BYTES_LIMIT / 8 of them: each run is compared with
   what the earlier ones left, so the sum is never formed before it is known to fit. *)
fn sized{b,i,l:nat | 1 <= i}(
    limits: OtContextLimits,
    back: int(b),
    input: int(i),
    look: int(l)
):<1> GlyphWindowRead = let
    val limit = GLYPH_ALLOCATION_BYTES_LIMIT / 8
in
    if back > limit then
        WindowRejected(WindowCapacity())
    else if input > limit - back then
        WindowRejected(WindowCapacity())
    else if look > (limit - back) - input then
        WindowRejected(WindowCapacity())
    else let
        val slots = (back + input) + look
        val glyphs = bufn_make(4 * slots)
        and nodes = bufn_make(4 * slots)
    in
        WindowAllocated(GlyphContextWindow(glyphs, nodes, limits, slots))
    end
end

implement glyph_window_make(limits) = let
    val back = airlock_int(limits.back)
    and input = airlock_int(limits.input)
    and look = airlock_int(limits.look)
in
    if back < 0 then
        WindowRejected(WindowReference())
    else if input < 1 then
        WindowRejected(WindowReference())
    else if look < 0 then
        WindowRejected(WindowReference())
    else
        sized(limits, back, input, look)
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

fn swap{c,i,j:nat | 4 * i + 4 <= c; 4 * j + 4 <= c}(
    b: !BufN(c),
    a: int(i),
    c: int(j)
):<!wrt> void = let
    val first = bufn_get32(b, a)
    and second = bufn_get32(b, c)
in
    bufn_set32(b, a, second);
    bufn_set32(b, c, first)
end

(* Two cursors walk towards each other over the k filled slots (4*k <= c). *)
fun reverse{c:nat | c <= SZ_MAX}{i,j:int | 0 <= i; i <= j + 1; 4 * j + 4 <= c} .<j+1-i>. (
    glyphs: !BufN(c),
    nodes: !BufN(c),
    index: int(i),
    last: int(j)
):<!wrt> void =
    if index < last then let
        val () = swap(glyphs, index, last)
        and () = swap(nodes, index, last)
    in
        reverse(glyphs, nodes, index + 1, last - 1)
    end else
        ()

fn flip{c,k:nat | c <= SZ_MAX; 4 * k <= c}(
    glyphs: !BufN(c),
    nodes: !BufN(c),
    count: int(k)
):<!wrt> void =
    if count = 0 then
        ()
    else
        reverse(glyphs, nodes, 0, count - 1)

implement glyph_window_reverse(glyphs, nodes, count) = flip(glyphs, nodes, count)
