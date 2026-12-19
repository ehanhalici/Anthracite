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

(* The number of records built. *)
fun fold_region_build{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    regions: &Buf >> _
):<1> [n:nat | n <= SZ_MAX] int(n)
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
