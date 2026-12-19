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
staload "data_font/glyph/core/glyph_neighbor_types.sats"
staload "data_font/glyph/core/glyph_neighbor_work.sats"

fn selected{nb:nat}{n:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    o: GlyphWindowSelection,
    node: GlyphNode(n)
):<1> GlyphWindowStatus = let
    val core = glyph_storage_core(s, node)
in
    if not(glyph_pass_selected(o.selection, core.mask))
        orelse not(glyph_metadata_allows_glyph(b, m, o.flags, o.set, core.glyph, core.unicodeKind))
    then
        WindowSkipped()
    else
        WindowReady()
end

implement glyph_window_check(b, m, s, meta, o, node) =
    case+ glyph_neighbor_check(m, meta, o.flags, o.set) of
    | NeighborDomain() => WindowDomain()
    | NeighborReference() => WindowReference()
    | NeighborNode() => WindowReference()
    | NeighborEnd() => WindowReference()
    | NeighborFound() =>
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => WindowReference()
        | @{found = true, at = live} => selected(b, m, s, o, node)
