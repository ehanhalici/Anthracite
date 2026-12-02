#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"

implement glyph_run_reserve(run, capacity) = let
    val wanted = airlock_int(capacity)
in
    if wanted < 0 then let
        val () = println!("event=glyph_run_reserve status=rejected reason=negative_capacity")
    in
        GlyphRunEdited(run, GlyphCapacity())
    end else if not(glyph_storage_capacity(wanted)) then
        GlyphRunEdited(run, GlyphCapacity())
    else let
        val+ ~GlyphRun(phase, meta, storage) = run
        val count = glyph_storage_count(storage)
    in
        if wanted <= count then
            GlyphRunEdited(GlyphRun(phase, meta, storage), GlyphUnchanged())
        else let
            val target = glyph_storage_make(wanted)
            val () = glyph_storage_copy(storage, target)
            val () = glyph_storage_dispose(storage)
        in
            GlyphRunEdited(GlyphRun(phase, meta, target), GlyphUpdated())
        end
    end
end
