#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/run/glyph_run_work.sats"

fn view{n:nat}(s: !GlyphStorage(n), at: GlyphNode(n)):<> GlyphView = let
    val l = glyph_storage_links(s, at)
in
    @{
        kind = GlyphPresent(),
        core = glyph_storage_core(s, at),
        links = @{life = l.life, previous = l.previous, next = l.next},
        position = glyph_storage_position(s, at)
    }
end

implement glyph_run_query(run, node) = let
    val+ GlyphRun(phase, meta, s) = run
    var mm: GlyphRunMeta = meta
in
    case+ glyph_run_live(s, mm, airlock_int(node)) of
    | @{found = false, at = _} => @{
            kind = GlyphMissing(),
            core = glyph_core_empty(),
            links = @{life = GlyphVacant(), previous = ~1, next = ~1},
            position = glyph_position_empty()
        }
    | @{found = true, at = at} => view(s, at)
end
