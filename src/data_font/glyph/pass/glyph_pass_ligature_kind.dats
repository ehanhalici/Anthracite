#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"

fn mark(kind: GdefGlyphKind):<> bool =
    case+ kind of
    | GlyphMark() => true
    | GlyphBase() => false
    | GlyphLigature() => false
    | GlyphUnclassified() => false
    | GlyphComponent() => false

datatype MarkScan =
      ScanMarks
    | ScanOther
    | ScanAbsent

(* The entry of the step with left entries still to scan is k - left. *)
fun rest{n,c,k,l:nat | 4 * k <= c; l <= k}{gm:nat} .<l>. (
    left: int(l),
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    nodes: !BufN(c),
    count: int(k)
):<> MarkScan =
    if left = 0 then
        ScanMarks()
    else
        case+ glyph_storage_node(s, bufn_get32(nodes, count - left)) of
        | @{found = false, at = _} => ScanAbsent()
        | @{found = true, at = at} => let
                var core: GlyphCore = glyph_storage_core(s, at)
                val property = glyph_metadata_core_property_of(m, core)
            in
                if mark(property.property.kind) then
                    rest(left - 1, m, s, nodes, count)
                else
                    ScanOther()
            end

fn first_kind{n,c:nat}{k:pos | 4 * k <= c}{gm:nat}(
    m: !GlyphMetadataOf(gm),
    s: !GlyphStorage(n),
    nodes: !BufN(c),
    count: int(k)
):<> GlyphLigatureKind =
    case+ glyph_storage_node(s, bufn_get32(nodes, 0)) of
    | @{found = false, at = _} => LigatureUnread()
    | @{found = true, at = at} => let
            var core: GlyphCore = glyph_storage_core(s, at)
            val property = glyph_metadata_core_property_of(m, core)
        in
            case+ property.property.kind of
            | GlyphMark() => LigatureMarks()
            | GlyphBase() => LigatureBaseMarks()
            | GlyphLigature() => LigatureCompound()
            | GlyphComponent() => LigatureCompound()
            | GlyphUnclassified() => LigatureCompound()
        end

implement glyph_ligature_kind(m, s, nodes, count) =
    case+ rest(count - 1, m, s, nodes, count) of
    | ScanOther() => LigatureCompound()
    | ScanAbsent() => LigatureUnread()
    | ScanMarks() => first_kind(m, s, nodes, count)
