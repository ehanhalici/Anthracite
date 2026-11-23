#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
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

fun fold_region_build{nD1,tD1:nat}(d: !DocOf(nD1, tD1), regions: &Buf >> _): int
fun fold_region_count(regions: !Buf): int
(* The record idx (parsed once against the table's length), or None when the
   table holds no such record: the caller owns the miss. fold_region_of_line
   and fold_region_find_by_offset return ~1 when no record matches (callers test it). *)
fun fold_region_row(regions: &Buf >> _, idx: int): Option_vt(DocRegion)
fun fold_region_of_line(regions: &Buf >> _, line: int): int
fun fold_region_find_by_offset(regions: &Buf >> _, off: int): int

fun fold_regions_compute_hidden{nD1,tD1:nat}(d: !DocOf(nD1, tD1), regions: &Buf >> _, hidden: &Buf >> _): void
fun fold_region_line_hidden(hidden: !Buf, line: int): int
