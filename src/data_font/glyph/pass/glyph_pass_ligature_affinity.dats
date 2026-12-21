#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"

fn owner_id(core: &GlyphCore, node: Nat):<> GlyphLinkId =
    case+ core.association of
    | LigatureOwner() => node
    | Unassociated() => ~1
    | LigatureMark() => ~1
    | LigatureForward() => ~1

fun skipped{nb:nat}{n,k:nat}{gm:nat | gm <= nb} .<k>. (
    left: int(k),
    b: !BufN(nb),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    f: OtLookupFlags,
    set: natLte(65535),
    node: GlyphLink(n),
    owner: GlyphLinkId,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphLigatureAffinity =
    if node < 0 then
        LigatureIncompatible()
    else let
        val steps = remaining
    in
        if steps <= 0 then
            LigatureAffinityCapacity()
        else if left = 0 then
            LigatureIncompatible()
        else let
            val () = remaining := steps - 1
            val core = glyph_storage_core(s, node)
            and links = glyph_storage_links(s, node)
        in
            if ieq(node, owner) then (
                if glyph_metadata_allows_glyph(b, m, f, set, core.glyph, core.unicodeKind) then
                    LigatureIncompatible()
                else
                    LigatureCompatible()
            ) else let
                val a = glyph_run_association(s, meta, node)
            in
                if a.found andalso ieq(a.owner, owner) then
                    skipped(left - 1, b, m, s, meta, f, set, links.previous, owner, remaining)
                else
                    LigatureIncompatible()
            end
        end
    end

implement glyph_ligature_affinity(b, m, s, meta, f, set, first, candidate, remaining) = let
    val a = glyph_run_association(s, meta, first)
    and c = glyph_run_association(s, meta, candidate)
in
    if a.found then (
        if c.found andalso ieq(a.owner, c.owner) andalso ieq(a.component, c.component) then
            LigatureCompatible()
        else let
            val links = glyph_storage_links(s, first)
            val live = meta.live
        in
            skipped(live, b, m, s, meta, f, set, links.previous, a.owner, remaining)
        end
    ) else let
        var firstCore: GlyphCore = glyph_storage_core(s, first)
    in
        if not(c.found) orelse ieq(c.owner, owner_id(firstCore, first)) then
            LigatureCompatible()
        else
            LigatureIncompatible()
    end
end
