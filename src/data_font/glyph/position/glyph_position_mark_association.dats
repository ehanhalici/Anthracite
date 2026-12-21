#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position_mark_work.sats"

typedef Affinity = @{
    id = GlyphLinkId,
    component = Nat
}

(* clamp: a node id is a row of the storage, far below SZ_MAX; the id after it stops there *)
fn after{i:nat}(id: int(i)):<> Sz = if id < SZ_MAX_VALUE then id + 1 else SZ_MAX_VALUE

fn affinity{n:nat}(s: !GlyphStorage(n), meta: &GlyphRunMeta, node: GlyphNode(n)):<1> Affinity = let
    val core = glyph_storage_core(s, node)
in
    case+ core.association of
    | Unassociated() => @{id = 0, component = 0}
    | LigatureForward() => @{id = 0, component = 0}
    | LigatureOwner() => @{id = after(node), component = 0}
    | LigatureMark() => let
            val a = glyph_run_association(s, meta, node)
        in
            if a.found then
                @{id = after(a.owner), component = a.component + 1}
            else
                @{id = 0, component = 0}
        end
end

implement glyph_position_mark_affinity(s, meta, node, parent) = let
    val a = affinity(s, meta, node)
    and c = affinity(s, meta, parent)
in
    if ieq(a.id, c.id) then
        ieq(a.id, 0) orelse ieq(a.component, c.component)
    else
        (igt(a.id, 0) andalso ieq(a.component, 0)) orelse (igt(c.id, 0) andalso ieq(c.component, 0))
end

implement glyph_position_mark_component{n,c}(s, meta, node, parent, count) = let
    val a = glyph_run_association(s, meta, node)
    val k = a.component
in
    if a.found andalso ieq(a.owner, parent) then
        (if k < count - 1 then k else count - 1)
    else
        count - 1
end
