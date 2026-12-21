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
    scale: GlyphScaleIn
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

(* The one place a caller's plain size is read as a ppem: 1 .. 65535, or 0 for any other number. *)
fn ppem_read(size: int):<> natLte(65535) = let
    val p = llint_of_any_int(size)
in
    if p < 1LL then
        0
    else if p > 65535LL then
        0
    else
        int_of_llint(p)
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
    val px = ppem_read(x)
    and py = ppem_read(y)
in
    if ine(info.glyphs, meta.glyphs) then
        PositionRejected(run, PositionDomain())
    else if px < 1 then
        PositionRejected(run, PositionDomain())
    else if py < 1 then
        PositionRejected(run, PositionDomain())
    else
        checked(b, info, run, @{units = info.units, xPpem = px, yPpem = py})
end
