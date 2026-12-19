#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/glyph/position/glyph_position_work.sats"
staload "data_font/sfnt/sfnt.sats"

fn checked{nb:nat}(
    b: !BufN(nb),
    info: SfntInfo,
    run: GlyphRun(2),
    scale: GlyphScale
):<1> GlyphPositionRead = let
    val+ @GlyphRun(phase, meta, s) = run
    var read: GlyphRunMeta = meta
    val cache = glyph_position_cache_make(glyph_storage_count(s))
    val status = glyph_position_nominal_bytes(b, info, scale, s, read, cache)
    val () =
        if glyph_position_ready(status) then
            glyph_position_cache_commit(cache, s)
        else
            ()
    val () = glyph_position_cache_dispose(cache)
    prval () = fold@(run)
in
    if glyph_position_ready(status) then
        PositionInitialized(PositionAccumulating(run, scale))
    else
        PositionRejected(run, status)
end

implement glyph_position_initialize(face, run, x, y) = let
    val+ SfntFace(b, info, _) = face
    val () = buf_index_borrow(b)
    val r = glyph_position_initialize_bytes(b, info, run, x, y)
    val () = buf_unindex_borrow(b)
in
    r
end

implement glyph_position_initialize_bytes(b, info, run, x, y) = let
    val meta = glyph_run_meta(run)
    val scale: GlyphScale = @{units = info.units, xPpem = x, yPpem = y}
in
    if ine(info.glyphs, meta.glyphs)
        orelse ilt(x, 1)
        orelse igt(x, WORD16_MAX_VALUE)
        orelse ilt(y, 1)
        orelse igt(y, WORD16_MAX_VALUE)
    then
        PositionRejected(run, PositionDomain())
    else
        checked(b, info, run, scale)
end
