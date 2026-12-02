#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_font/glyph/core/glyph_nominal.sats"
staload "data_font/glyph/core/glyph_nominal_work.sats"

fun populate{nb:nat}{k:nat}(
    dir: !BufN(3392),
    b: !BufN(nb),
    info: SfntInfo,
    db: !UnicodeDb,
    text: !ScalarText,
    run: GlyphRun(0),
    mask: uint,
    count: int(k)
): GlyphRunCreated = let
    val+ ~GlyphRun(phase, meta, s) = run
    var m: GlyphRunMeta = meta
in
    if glyph_nominal_fill_bytes(dir, b, info, db, text, s, mask, count) then
        GlyphRunCreated(GlyphRun(phase, glyph_nominal_meta(m, count), s))
    else let
        val () = glyph_storage_dispose(s)
    in
        GlyphRunRejected(GlyphCapacity())
    end
end

implement glyph_nominal_read(face, db, text, font, mask) = let
    val+ SfntFace(b, info, _) = face
    val dir = bufn_make(3392)
    val () = sfnt_direct_fill_buf(dir, b, info)
    val () = buf_index_borrow(b)
    val r = glyph_nominal_read_bytes(dir, b, info, db, text, font, mask)
    val () = buf_unindex_borrow(b)
    val () = bufn_free(dir)
in
    r
end

implement glyph_nominal_read_bytes(dir, b, info, db, text, font, mask) = let
    val count = scalar_count(text)
    val length = glyph_nominal_source_extent(text)
in
    if length < 0 then let
        val () = println!("event=glyph_nominal status=rejected reason=negative_scalar_end")
    in
        GlyphRunRejected(GlyphNode())
    end else
        case+ glyph_run_make(font, info.glyphs, length, count) of
        | ~GlyphRunRejected(status) => GlyphRunRejected(status)
        | ~GlyphRunCreated(run) => populate(dir, b, info, db, text, run, mask, count)
end
