#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "mem_array.hats"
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
fn sized{b,i,l:nat | 1 <= i; b <= 65535; i <= 65535; l <= 65535}(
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
        and nodes = mem_array_make_elt<Nat>(g1int2uint_int_size(slots), 0)
        val limits: GlyphWindowLimits(b, i, l) = @{back = back, input = input, look = look}
    in
        WindowAllocated(GlyphContextWindow(glyphs, nodes, limits, slots))
    end
end

implement glyph_window_make(limits) = let
    val back = limits.back
    and input = limits.input
    and look = limits.look
in
    if input < 1 then
        WindowRejected(WindowReference())
    else
        sized(back, input, look)
end

implement glyph_window_dispose(w) = let
    val+ ~GlyphContextWindow(glyphs, nodes, limits, count) = w
in
    bufn_free(glyphs);
    mem_array_free<Nat>(nodes, g1int2uint_int_size(count))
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
    arrayptr_set_at<Nat>(nodes, g1int2uint_int_size(index), node)
end

fn swap_glyphs{c,i,j:nat | 4 * i + 4 <= c; 4 * j + 4 <= c}(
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

fn swap_nodes{q,i,j:nat | i < q; j < q}(
    nodes: !arrayptr(Nat, q),
    a: int(i),
    c: int(j)
):<!wrt> void = let
    val first = arrayptr_get_at<Nat>(nodes, g1int2uint_int_size(a))
    and second = arrayptr_get_at<Nat>(nodes, g1int2uint_int_size(c))
    val () = arrayptr_set_at<Nat>(nodes, g1int2uint_int_size(a), second)
in
    arrayptr_set_at<Nat>(nodes, g1int2uint_int_size(c), first)
end

(* Two cursors walk towards each other over the k filled slots (4*k <= c, k <= q). *)
fun reverse{c,q:nat | c <= SZ_MAX}{i,j:int | 0 <= i; i <= j + 1; 4 * j + 4 <= c; j < q} .<j+1-i>. (
    glyphs: !BufN(c),
    nodes: !arrayptr(Nat, q),
    index: int(i),
    last: int(j)
):<!wrt> void =
    if index < last then let
        val () = swap_glyphs(glyphs, index, last)
        and () = swap_nodes(nodes, index, last)
    in
        reverse(glyphs, nodes, index + 1, last - 1)
    end else
        ()

fn flip{c,q,k:nat | c <= SZ_MAX; 4 * k <= c; k <= q}(
    glyphs: !BufN(c),
    nodes: !arrayptr(Nat, q),
    count: int(k)
):<!wrt> void =
    if count = 0 then
        ()
    else
        reverse(glyphs, nodes, 0, count - 1)

implement glyph_window_reverse(glyphs, nodes, count) = flip(glyphs, nodes, count)
