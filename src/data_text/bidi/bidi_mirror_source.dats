#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/source/text_source.sats"
staload "data_text/bidi/bidi_mirror.sats"
#include "data_text/unicode/buf_view.hats"
staload "data_text/unicode/unicode_sort.sats"
fun mirror_source_exhausted(): int = anth_die_int()

fun scalar_valid(cp: int): bool =
  ige(cp,0) andalso ilt(cp,1114112) andalso not(ige(cp,UNICODE_SURROGATE_START) andalso ile(cp,57343))

fun row{c:nat}(source: !Buf, output: !BufN(c), start: int, finish: int, count: int): int = let
  var position: int = start
  val cp = text_hex(source,position,finish)
  val first_end = position
  val separator = text_skip_space(source,position,finish)
  val () = position := text_skip_space(source,iadd(separator,1),finish)
  val paired_start = position
  val mirror = text_hex(source,position,finish)
  val valid = scalar_valid(cp) andalso scalar_valid(mirror)
    andalso igt(first_end,start) andalso igt(position,paired_start)
    andalso ieq(buf_get(source,separator),CHAR_SEMICOLON)
in if not(valid) then ~1 else let
    val () = bv_set32(output,imul(count,2),cp)
    val () = bv_set32(output,iadd(imul(count,2),1),mirror)
  in iadd(count,1) end end

fun rows {c,n:nat} .<n>. (n: int(n), source: !Buf, output: !BufN(c), p: int, count: int): int =
  if ige(p,buf_len(source)) then count else if n = 0 then mirror_source_exhausted() else let
    val finish = text_line_end(source,p,buf_len(source))
    val start = text_skip_space(source,p,finish)
    val comment = ige(start,finish) orelse ieq(buf_get(source,start),CHAR_HASH)
    val next = if comment then count else row(source,output,start,finish,count)
  in if ilt(next,0) then ~1 else rows(n-1,source,output,iadd(finish,1),next) end

fun unique_rows {c,n:nat} .<n>. (n: int(n), output: !BufN(c), i: int, previous: int): bool =
  if n = 0 then true else let
    val cp = bv_get32(output,imul(i,2))
  in igt(cp,previous) andalso unique_rows(n-1,output,iadd(i,1),cp) end

fun rejected(output: Buf): MirrorLoad = let val () = buf_free(output) in MirrorsRejected(@{failure=MirrorData(),code=0}) end
(* Sorted, unique rows become the indexed table (capacity checked once). *)
fun indexed{n:nat}(output: Buf, count: int(n)): MirrorLoad = let
  val [c:int] rows = buf_index_open(output)
in if bufn_capacity(rows) >= 8*count then MirrorsLoaded(BidiMirrors(rows,count)) else rejected(buf_index_close(rows)) end
fun accept(output: Buf, count: int): MirrorLoad =
  if ile(count,0) then rejected(output) else let
    val () = unicode_rows_sort(output,count,2,0)
    val [c:int] table = buf_index_open(output)
    val valid = unique_rows(airlock_nat(count),table,0,~1)
  in if valid then indexed(buf_index_close(table),airlock_nat(count)) else rejected(buf_index_close(table)) end

implement bidi_mirrors_parse(source) = let
  val [c:int] output = buf_index_open(buf_make(imul(buf_len(source),8)))
  val count = rows(airlock_nat(iadd(buf_len(source),1)),source,output,0,0)
in accept(buf_index_close(output),count) end

implement bidi_mirrors_load(path) = case+ text_file_read(path) of
  | ~TextFileError(code) => MirrorsRejected(@{failure=MirrorIo(),code=code})
  | ~TextFile(source) => let
      val result = bidi_mirrors_parse(source)
      val () = buf_free(source)
    in result end
