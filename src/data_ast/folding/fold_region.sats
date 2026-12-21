#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "foundation/arith.sats"
staload "data_ast/document/doc.sats"

(* What a region folds: an indented block, a heading's section or a delimited block. *)
macdef FR_PLAIN = 0
macdef FR_HEADING = 1
macdef FR_DELIMITED = 2

typedef RegionKind = [k:nat | k <= 2] int(k)

(* A fold region: the owner line o, which stays visible, the line e after the last one it hides
   (at least one), the byte offset of the owner's start and the kind. *)
typedef DocRegion = [o,e:nat | o + 1 < e; e <= SZ_MAX] @{
    owner = int(o),
    fend = int(e),
    offset = DocPos,
    kind = RegionKind
}

(* The most records a table holds: their 16 bytes each stay a size. *)
stadef FR_RECORDS_MAX = 67108863

macdef FR_RECORDS_MAX_VALUE = 67108863

(* The regions of a document: n records in room for c, sorted by owner once built. *)
datavtype FoldTableOf(int) =
    | {n,c:nat | n <= c; c <= FR_RECORDS_MAX}{l:addr} FoldTableOf(n) of (
          arrayptr(DocRegion, l, c),
          int(c),
          int(n)
      )

vtypedef FoldTable = [n:nat] FoldTableOf(n)

(* An empty table with room for c records. *)
fun fold_table_make{c:nat | c <= FR_RECORDS_MAX}(room: int(c)):<1> FoldTableOf(0)
fun fold_table_free{n:nat}(regions: FoldTableOf(n)):<1> void

(* A size the fold tables do not hold, met by the build (which keeps what it has): the text
   bytes, the owner line of a region past the table, the line of a frame past the scan stack. *)
datatype FoldReason =
    | FoldTextTooLarge
    | FoldTooManyRegions
    | FoldTooManyFrames

(* A list of rejections: the build collects them latest first and returns them earliest first. *)
datavtype FoldRejectionsOf(int) =
    | FoldReasonsEnd(0)
    | {n:nat} FoldReasonsMore(n + 1) of (FoldReason, Sz, FoldRejectionsOf(n))

vtypedef FoldRejections = [n:nat] FoldRejectionsOf(n)

(* The words of a rejection's log line: event=<event> status=rejected reason=<name> <key>=v. *)
fun fold_reason_event(r: FoldReason):<> string
fun fold_reason_name(r: FoldReason):<> string
fun fold_reason_key(r: FoldReason):<> string
(* The rejections in the order they happened, the earliest first. *)
fun fold_rejections_in_order{n:nat}(r: FoldRejectionsOf(n)):<> FoldRejectionsOf(n)
(* Rejections a caller does not report (the fold tests count records only). *)
fun fold_rejections_free{n:nat}(r: FoldRejectionsOf(n)):<> void

(* The regions of the document, in place of the ones the table held; the result is what the build
   rejected on the way. *)
fun fold_region_build{nD1,tD1:nat}(d: !DocOf(nD1, tD1), regions: &FoldTable >> _):<1> FoldRejections
fun fold_region_count{n:nat}(regions: !FoldTableOf(n)):<> [n <= FR_RECORDS_MAX] int(n)
fun fold_region_at{n:nat}{i:nat | i < n}(regions: !FoldTableOf(n), i: int(i)):<!ntm> DocRegion
(* The first region the line owns, or ~1 when it owns none. *)
fun fold_region_of_line{n:nat}(
    regions: !FoldTableOf(n),
    line: Sz
):<1> [r:int | ~1 <= r; r < n] int(r)

fun fold_regions_compute_hidden{nD1,tD1:nat}{n:nat}(
    d: !DocOf(nD1, tD1),
    regions: !FoldTableOf(n),
    hidden: &Buf >> _
):<1> void
(* 0 or 1; a line outside the table is not hidden (0). *)
fun fold_region_line_hidden{l:int}(hidden: !Buf, line: int(l)):<1> [h:nat | h < 256] int(h)
