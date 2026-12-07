staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/glyph/pass/glyph_pass_ligature_work.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_work.sats"
#include "font/opentype/substitution/gsub_ligatures_holder.hats"

(* Font-aware GSUB 4 over a holder of a bound ligature-set subtable. The caller keeps immutable font bytes
   alive. This pass preserves source spans and attachment component history, and commits only after the
   complete pass succeeds. The subtable was bound to the first m bytes of its image: read with fewer, the
   pass is one logged reference rejection. *)
fun glyph_pass_ligature{nb:nat}{gm:nat | gm <= nb}(
    b: !BufN(nb),
    t: !GsubLigatures,
    m: !GlyphMetadataOf(gm),
    run: GlyphRun(1),
    f: OtLookupFlags,
    set: int,
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val+ ~GlyphRun(phase, meta0, s) = run
    var meta: GlyphRunMeta = meta0
    val+ GsubLigatures(info) = t
in
    if info.image <= bufn_capacity(b) then let
        val status = glyph_ligature_check(m, meta, info.glyphs, f, set, 1)
    in
        case+ status of
        | GlyphPassApplied() => let
                val tables = ot_ligation_tables_append(ot_ligation_tables_make(info.image, 1), info)
                val result = glyph_ligature_apply(
                    b,
                    tables,
                    info.maximum,
                    m,
                    phase,
                    meta,
                    s,
                    f,
                    set,
                    selection
                )
                val () = ot_ligation_tables_dispose(tables)
            in
                result
            end
        | GlyphPassDomain() => GlyphPassResult(GlyphRun(phase, meta, s), status, 0, 0)
        | GlyphPassReference() => GlyphPassResult(GlyphRun(phase, meta, s), status, 0, 0)
        | GlyphPassCapacity() => GlyphPassResult(GlyphRun(phase, meta, s), status, 0, 0)
    end else let
        val () =
            println!("event=glyph_pass status=rejected reason=ligature_image_shorter_than_table")
    in
        GlyphPassResult(GlyphRun(phase, meta, s), GlyphPassReference(), 0, 0)
    end
end
