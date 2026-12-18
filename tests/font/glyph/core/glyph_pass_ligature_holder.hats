staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_work.sats"
staload "font/glyph/substitution/glyph_substitution_apply_contracts.sats"
#include "font/opentype/substitution/gsub_ligatures_holder.hats"

(* Font-aware GSUB 4 over a holder of a bound ligature-set subtable, as a lookup of that one subtable. The
   subtable was bound to the first m bytes of its image: read with fewer, the pass is one logged reference
   rejection. *)
fun glyph_pass_ligature{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GsubLigatures,
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    f: OtLookupFlags,
    set: natLte(65535),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val+ GsubLigatures(info) = t
in
    if info.image <= bufn_capacity(b) then let
        var remaining: WorkLeft = GLYPH_WORK_BUDGET
        val head: OtLookupInfo(1) = @{
            span = info.span,
            action = SubLigature(),
            flags = f,
            count = 1,
            markSet = set
        }
        val tables = ot_ligation_tables_append(ot_ligation_tables_make(info.image, 1), info)
        var entry = SubstitutionGraphLigature(
            head,
            OtLigationLookupAt(head, max(airlock_int(info.glyphs), 0), info.maximum, tables)
        )
        val result = substitution_test_entry(
            b,
            entry,
            info.glyphs,
            m,
            run,
            @{selection = selection, alternate = 1},
            remaining
        )
        val () = ot_substitution_graph_entry_dispose(entry)
    in
        result
    end else let
        val () =
            println!("event=glyph_pass status=rejected reason=ligature_image_shorter_than_table")
    in
        GlyphPassResult(run, GlyphPassReference(), 0, 0)
    end
end
