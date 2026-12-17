(* The work a pure module counts in its own data instead of the performance counters: each
   thread's Font holds one tally (font_count, font_tally_take), and the shell publishes it to the
   counters of that thread (core_runtime/work_publish.sats), so the totals and each thread's
   share are the ones the counters had when the modules noted the work themselves.

   A count is a 32-bit unsigned word: the shell publishes the tally after every event batch and
   frame, and no frame does 2^32 of any of this work. *)

datatype WorkCount =
    | CountWrapBuilds
    | CountWrapLines
    | CountPaintRows
    | CountEmbedHits
    | CountEmbedMisses
    | CountMediaIndexBuilds

typedef WorkTally = @{
    wrap_builds = uint,
    wrap_lines = uint,
    paint_rows = uint,
    embed_hits = uint,
    embed_misses = uint,
    media_index_builds = uint
}

fun work_tally_zero():<> WorkTally

(* The tally with one more of k. *)
fun work_tally_count(t: WorkTally, k: WorkCount):<> WorkTally
