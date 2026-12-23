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
    | CountShapeCalls
    (* a full document layout; a document layout updated in place *)
    | CountLayoutBuilds
    | CountLayoutUpdates

typedef WorkTally = @{
    wrap_builds = uint,
    wrap_lines = uint,
    paint_rows = uint,
    embed_hits = uint,
    embed_misses = uint,
    media_index_builds = uint,
    shaped_bytes = uint,
    shape_heap_allocs = uint,
    shape_calls = uint,
    layout_builds = uint,
    layout_updates = uint
}

fun work_tally_zero():<> WorkTally

(* The tally with one more of k. *)
fun work_tally_count(t: WorkTally, k: WorkCount):<> WorkTally

(* Work counted by amount: the source bytes a shaping call read, the heap allocations it made. *)
datatype WorkAmount =
    | AmountShapedBytes
    | AmountShapeHeapAllocs

(* The tally with n more of k; an n of 0 or less adds nothing, as performance_note adds nothing. *)
fun work_tally_add{n:int}(t: WorkTally, k: WorkAmount, n: int(n)):<> WorkTally

(* A stored word read below 0 where only naturals are written. *)
typedef NegativeWord = [v:int | v < 0] int(v)

(* A shaping read that found a face other than the one its cache was parsed from: the parse proved
   every word of the tables inside them, so only bytes that changed since can be wrong. The run is
   refused, and the shell logs the fault. *)
datatype TableFault =
    (* no fault of a table: the line of the refused run that follows is all there is to say *)
    | FaultNone
    (* the image is shorter than the one the cache was parsed from *)
    | FaultShapeImage
    | FaultDevice
    | FaultContextSet
    | FaultContextRule
    | FaultContextAction
    | FaultSequence
    | FaultLigatureTable
    | FaultLigatureOffset
    | FaultLigatureRule

(* What a pure module found wrong while it worked, kept on the Font of its thread with the tally
   (font_report, font_reports_take) until the shell logs it (core_runtime/work_publish.sats) with
   the text the module logged itself before. *)
datavtype WorkReport =
    | ReportWrapKeptOneRow of ()
    | ReportWrapStoredUnwrapped of ()
    | ReportRowsFull of ()
    (* a stored word that is no position: a negative value *)
    | ReportBrokenRow of (NegativeWord)
    (* the reason and the line as the worker's record holds it (a negative line is one of the reasons) *)
    | ReportShapedRefused of (string, int)
    (* a line the row tables do not hold, met while looking for a pending line *)
    | ReportLineOutsideTable of (Nat)
    (* a position the projection read as negative: which read, and the value *)
    | ReportNegativePosition of (string, NegativeWord)
    (* Shaping a span: a part the face could not shape
       (reason code, detail, source start, source end, script code); the first scalar of a part no
       face covers, or none when the part starts past the text. *)
    | ReportSpanShaping of ([k:pos | k <= 6] int(k), Nat, Nat, Nat, Nat)
    | ReportSpanCoverage of (Nat)
    | ReportSpanCoverageNone of ()
    (* why the tables of a face refused a run *)
    | ReportTableFault of (TableFault)
    (* how many lookups of a face only delete glyphs and are left out of its shaping *)
    | ReportInertLookups of (Nat)

datavtype WorkReportList(int) =
    | WorkReportsNil(0) of ()
    | {n:nat} WorkReportsCons(n + 1) of (WorkReport, WorkReportList(n))

vtypedef WorkReports = [n:nat] WorkReportList(n)

fun work_reports_free{n:nat}(xs: WorkReportList(n)):<> void
(* xs, newest first, turned to the order the reports were made. *)
fun work_reports_in_order{n:nat}(xs: WorkReportList(n)):<> WorkReportList(n)
