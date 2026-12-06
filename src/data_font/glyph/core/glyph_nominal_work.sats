staload "mem.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_db.sats"

fun glyph_nominal_fill{n,k:nat}(
    face: !SfntFace,
    db: !UnicodeDb,
    text: !ScalarText,
    storage: !GlyphStorage(n),
    mask: uint,
    count: int(k)
): bool
fun glyph_nominal_fill_bytes{nb:nat}{n,k:nat}(
    dir: !SfntCharMap,
    b: !BufN(nb),
    info: SfntInfo,
    db: !UnicodeDb,
    text: !ScalarText,
    storage: !GlyphStorage(n),
    mask: uint,
    count: int(k)
): bool
fun glyph_nominal_meta{k:nat}(meta: &GlyphRunMeta, count: int(k)): GlyphRunMeta
(* The end of the furthest scalar in the source: 0 or more. *)
fun glyph_nominal_source_extent(text: !ScalarText): [r:nat] int(r)
