staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"

fun glyph_pass_domain_check{gm:nat}(
    meta: &GlyphRunMeta,
    metadata: !GlyphMetadataOf(gm),
    glyphs: int,
    flags: OtLookupFlags,
    markSet: int,
    count: int
): GlyphPassStatus
fun glyph_pass_selected(selection: GlyphSelection, mask: uint): bool
(* Live node count the walk reports: meta.live when applied, else 0; ~1 (logged) when an applied walk carries a negative
   meta.live, which the caller must turn into GlyphPassReference. *)
fun glyph_pass_walk_live(w: GlyphPassWalk, meta: &GlyphRunMeta): Nat
fun glyph_pass_single_walk{nb:nat}{n:nat}(
    b: !BufN(nb),
    table: !GsubSingle,
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection
): GlyphPassWalk
