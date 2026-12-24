staload "foundation/arith.sats"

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
    (* the width of a text asked for; a write to the glyph atlas texture *)
    | CountWidthQueries
    | CountAtlasUploads
    (* a whole parse of a document; its folds computed; its visual rows indexed by node *)
    | CountAstParses
    | CountFoldPrepares
    | CountVisualIndexBuilds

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
    layout_updates = uint,
    width_queries = uint,
    atlas_uploads = uint,
    ast_parses = uint,
    fold_prepares = uint,
    visual_index_builds = uint,
    fold_node_visits = uint
}

fun work_tally_zero():<> WorkTally

(* The tally with one more of k. *)
fun work_tally_count(t: WorkTally, k: WorkCount):<> WorkTally

(* The counts of both tallies. *)
fun work_tally_join(a: WorkTally, b: WorkTally):<> WorkTally

(* Work counted by amount: the source bytes a shaping call read, the heap allocations it made; the
   nodes a fold computation visited. *)
datatype WorkAmount =
    | AmountShapedBytes
    | AmountShapeHeapAllocs
    | AmountFoldNodeVisits

(* The tally with n more of k; an n of 0 or less adds nothing, as performance_note adds nothing. *)
fun work_tally_add{n:int}(t: WorkTally, k: WorkAmount, n: int(n)):<> WorkTally

(* A stored word read below 0 where only naturals are written. *)
typedef NegativeWord = [v:int | v < 0] int(v)

(* Why a CFF glyph has no outline. *)
datatype CffRefusal =
    | CffOperationBudget
    | CffOperand
    | CffOperator
    | CffFontMatrix

(* Why a simple TrueType glyph was refused: too long for the outline tables, or cut short. *)
datatype SimpleRefusal =
    | SimpleTooManyContours
    | SimpleEndPointsCut
    | SimpleInstructionLengthCut
    | SimpleInstructionsCut
    | SimpleTooManyPoints
    | SimplePointTableFull
    | SimpleCoordinatesCut

(* Why a compound TrueType glyph, or the rest of its components, was dropped. *)
datatype CompoundRefusal =
    | CompoundDepth
    | CompoundHeaderCut
    | CompoundComponent

(* What a Font found wrong in its face, a glyph or a text (ReportFont). *)
datavtype FontReport =
    | ReportOutlineCff of (CffRefusal)
    | ReportOutlineSimple of (SimpleRefusal)
    | ReportOutlineCompound of (CompoundRefusal)
    (* a read of the face's bytes at a place proven in an image of another length *)
    | ReportFaceImageLength of ()
    (* a face metric below 0 where only naturals are drawn *)
    | ReportFaceMetric of (NegativeWord)
    (* the process-wide face source counter, or this thread's face id counter, read below 0 *)
    | ReportSourceCounter of ()
    | ReportRegistryCounter of ()
    (* the embedded table: its count, or the size of one face, outside what it can be *)
    | ReportEmbeddedCount of ()
    | ReportEmbeddedSize of ()
    (* drawing a shaped span stopped, or a text could not be laid out: which reason, by its code *)
    | ReportSpanRaster of ([k:pos | k <= 5] int(k))
    | ReportTextLayout of ([k:pos | k <= 9] int(k))
    (* a text asked of a Font without a text session: found by the query, or before it *)
    | ReportTextInactive of ()
    | ReportTextNoSession of ()
    (* a slice that is not inside its text *)
    | ReportTextSource of ()
    (* a width not in the metrics table, while its misses are traced: the length and the bucket *)
    | ReportMetricMiss of (Nat, Nat)

fun work_font_report_free(x: FontReport):<> void

(* A shaping read that found a face other than the one its cache was parsed from: the parse proved
   every word of the tables inside them, so only bytes that changed since can be wrong. The run is
   refused, and the shell logs the fault. *)
datatype TableFault =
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

(* An OpenType layout table of a face. *)
datatype FaceTable =
    | FaceTableGdef
    | FaceTableGsub
    | FaceTableGpos

(* What a pure module found wrong while it worked, kept on the Font of its thread with the tally
   (font_report, font_reports_take) until the shell logs it (core_runtime/work_publish.sats) with
   the text the module logged itself before. *)
datavtype WorkReport =
    | ReportWrapKeptOneRow of ()
    | ReportWrapStoredUnwrapped of ()
    | ReportRowsFull of ()
    (* a stored word that is no position: a negative value *)
    | ReportBrokenRow of (NegativeWord)
    (* a row record of a worker with a word that is no value of its field: the record's first word *)
    | ReportBrokenRecord of (Nat)
    (* more lines settled than were pending: the count left *)
    | ReportOverSettled of (NegativeWord)
    (* the reason and the line whose shaped rows, or whose row's paint, were refused *)
    | ReportShapedRefused of (string, Nat)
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
    | ReportFont of (FontReport)
    (* why the tables of a face refused a run *)
    | ReportTableFault of (TableFault)
    (* a table of a face its shaping goes without, as if the face had none: which, and the code of the
       OpenType reason it was refused for *)
    | ReportFaceTableDropped of (FaceTable, [k:pos | k <= 9] int(k))
    (* how many lookups of a face only delete glyphs and are left out of its shaping *)
    | ReportInertLookups of (Nat)
    (* A document's own: a size one of its tables does not hold (event, reason, key, value). *)
    | ReportTableRejected of (string, string, string, Nat)
    (* a parse that stopped early: the node limit, a range outside the text, a start past the text
       (the start, the text length) *)
    | ReportParseNodeLimit of ()
    | ReportParseTextRange of ()
    | ReportParseStartOutside of (Nat, Nat)
    (* an edit that would leave more lines than a line table holds *)
    | ReportLinesOutsideCapacity of ()
    (* a line or node past the records a layout table holds: field *)
    | ReportLayoutBeyond of (string)
    (* a layout value past the bound of its place (event, reason, value); a document height past an int
       (what the layout was made by, the height); changed rows past the last line (the first, the
       line count) *)
    | ReportLayoutValue of (string, string, llint)
    | ReportLayoutBeyondInt of (string, llint)
    | ReportLayoutDirtyPastEnd of (Nat, Nat)
    (* a value a document read back or was handed that is none of its field (reason, field, value) *)
    | ReportStoredValue of (string, string, [v:int | v >= ~SZ_MAX] int(v))

datavtype WorkReportList(int) =
    | WorkReportsNil(0) of ()
    | {n:nat} WorkReportsCons(n + 1) of (WorkReport, WorkReportList(n))

vtypedef WorkReports = [n:nat] WorkReportList(n)

fun work_reports_free{n:nat}(xs: WorkReportList(n)):<> void
(* One more report, the newest of xs. *)
fun work_reports_add(xs: &WorkReports >> _, x: WorkReport):<!wrt> void
(* xs, newest first, turned to the order the reports were made. *)
fun work_reports_in_order{n:nat}(xs: WorkReportList(n)):<> WorkReportList(n)

(* What one owner (a Font, a document) counted and reported since the shell last took it: the
   reports newest first. It is linear, so an owner that is freed hands it to its caller
   (doc_free) and no report is lost with it. *)
vtypedef PendingWork = @{
    tally = WorkTally,
    reports = WorkReports
}

fun pending_work_none():<> PendingWork
(* later, made after what `into` holds, added to it. *)
fun pending_work_join(into: &PendingWork >> _, later: PendingWork):<!wrt> void
(* The work moved out; w holds none after it. *)
fun pending_work_take(w: &PendingWork >> _):<!wrt> PendingWork
