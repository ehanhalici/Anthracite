#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "foundation/arith.sats"
staload "data_ast/document/doc.sats"

macdef FR_PLAIN = 0
macdef FR_HEADING = 1
macdef FR_DELIMITED = 2

macdef BYTES_PER_WORD = 4
macdef FR_OWNER = 0
macdef FR_END = 1
macdef FR_OFFSET = 2
macdef FR_KIND = 3
macdef FR_ENTRY_WORDS = 4
macdef FR_ENTRY_BYTES = FR_ENTRY_WORDS * BYTES_PER_WORD

(* A size the fold tables do not hold, met by the build (which keeps what it has): the text
   bytes, the line count, the owner line of a region past the table, the line of a frame past
   the scan stack. *)
datatype FoldReason =
    | FoldTextTooLarge
    | FoldTooManyLines
    | FoldTooManyRegions
    | FoldTooManyFrames

(* A list of rejections: the build collects them latest first and returns them earliest first. *)
datavtype FoldRejectionsOf(int) =
    | FoldReasonsEnd(0)
    | {n:nat} FoldReasonsMore(n + 1) of (FoldReason, int, FoldRejectionsOf(n))

vtypedef FoldRejections = [n:nat] FoldRejectionsOf(n)

(* The words of a rejection's log line: event=<event> status=rejected reason=<name> <key>=v. *)
fun fold_reason_event(r: FoldReason):<> string
fun fold_reason_name(r: FoldReason):<> string
fun fold_reason_key(r: FoldReason):<> string
(* The rejections in the order they happened, the earliest first. *)
fun fold_rejections_in_order{n:nat}(r: FoldRejectionsOf(n)):<> FoldRejectionsOf(n)
(* Rejections a caller does not report (the fold tests count records only). *)
fun fold_rejections_free{n:nat}(r: FoldRejectionsOf(n)):<> void

(* The records built and the sizes rejected on the way. *)
vtypedef FoldBuilt = @{
    count = [n:nat | n <= SZ_MAX] int(n),
    rejected = FoldRejections
}

fun fold_region_build{nD1,tD1:nat}(d: !DocOf(nD1, tD1), regions: &Buf >> _):<1> FoldBuilt
(* The number of records of the table (a negative table length is rejected visibly and reads as empty). *)
fun fold_region_count(regions: !Buf):<> [n:nat | n <= SZ_MAX] int(n)
(* The record idx (parsed once against the table's length), or None when the
   table holds no such record: the caller owns the miss. fold_region_of_line
   and fold_region_find_by_offset return ~1 when no record matches (callers test it). *)
fun fold_region_row(regions: &Buf >> _, idx: int):<!ntm> Option_vt(DocRegion)
fun fold_region_of_line(regions: &Buf >> _, line: int):<1> [r:int | r >= ~1; r < SZ_MAX] int(r)
fun fold_region_find_by_offset(
    regions: &Buf >> _,
    off: int
):<1> [r:int | r >= ~1; r < SZ_MAX] int(r)

fun fold_regions_compute_hidden{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    regions: &Buf >> _,
    hidden: &Buf >> _
):<1> void
(* 0 or 1; a line outside the table is not hidden (0). *)
fun fold_region_line_hidden{l:int}(hidden: !Buf, line: int(l)):<1> [h:nat | h < 256] int(h)
