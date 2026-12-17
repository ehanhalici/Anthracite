#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "foundation/work_tally.sats"
staload "data_font/resources/font.sats"
staload "core_runtime/performance.sats"
staload "core_runtime/work_publish.sats"

implement work_publish(t) = let
    val () = performance_note_total(PERF_WRAP_BUILDS, t.wrap_builds)
    val () = performance_note_total(PERF_WRAP_LINES, t.wrap_lines)
    val () = performance_note_total(PERF_PAINT_ROWS, t.paint_rows)
    val () = performance_note_total(PERF_EMBED_HITS, t.embed_hits)
    val () = performance_note_total(PERF_EMBED_MISSES, t.embed_misses)
in
    performance_note_total(PERF_MEDIA_INDEX_BUILDS, t.media_index_builds)
end

implement font_work_publish(f) = work_publish(font_tally_take(f))

implement font_work_publish_slot(slot) =
    case+ slot of
    | Some_vt(f) => font_work_publish(f)
    | None_vt() => ()
