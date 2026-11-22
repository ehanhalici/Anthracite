#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/source/text_source.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
#include "data_text/unicode/buf_view.hats"

fun bracket_source_exhausted(): int = anth_die_int()

fun kind_at(source: !Buf, p: int): int = case+ buf_get(source,p) of
  | 111 => 1 | 99 => 2 | _ => ~1

fun scalar_valid(cp: int): bool =
  ige(cp,0) andalso ilt(cp,1114112) andalso not(ige(cp,UNICODE_SURROGATE_START) andalso ile(cp,57343))

typedef ParsedRow = @{cp=int, paired=int, kind=int, valid=bool}

fun parse_row(source: !Buf, p: int, en: int): ParsedRow = let
  var next: int = p
  val cp = text_hex(source,next,en)
  val first_end = next
  val sep1 = text_skip_space(source,next,en)
  val () = next := text_skip_space(source,iadd(sep1,1),en)
  val paired_start = next
  val paired = text_hex(source,next,en)
  val paired_end = next
  val sep2 = text_skip_space(source,next,en)
  val kind = kind_at(source,text_skip_space(source,iadd(sep2,1),en))
  val valid = ieq(buf_get(source,sep1),CHAR_SEMICOLON) andalso ieq(buf_get(source,sep2),CHAR_SEMICOLON)
    andalso igt(first_end,p) andalso igt(paired_end,paired_start)
    andalso scalar_valid(cp) andalso scalar_valid(paired) andalso igt(kind,0)
in @{cp=cp,paired=paired,kind=kind,valid=valid} end

fun row{c:nat}(source: !Buf, rows: !BufN(c), p: int, en: int, count: int): int = let
  val parsed = parse_row(source,p,en)
  val previous = if ieq(count,0) then ~1 else bv_get32(rows,imul(isub(count,1),3))
in if not(parsed.valid) orelse ile(parsed.cp,previous) then ~1 else let
    val at = imul(count,3)
    val () = bv_set32(rows,at,parsed.cp)
    val () = bv_set32(rows,iadd(at,1),parsed.paired)
    val () = bv_set32(rows,iadd(at,2),parsed.kind)
  in iadd(count,1) end end

fun rows {c,n:nat} .<n>. (n: int(n), source: !Buf, output: !BufN(c), p: int, count: int): int =
  if ige(p,buf_len(source)) then count else if n = 0 then bracket_source_exhausted() else let
    val finish = text_line_end(source,p,buf_len(source))
    val start = text_skip_space(source,p,finish)
    val comment = ige(start,finish) orelse ieq(buf_get(source,start),CHAR_HASH)
    val next = if comment then count else row(source,output,start,finish,count)
  in if ilt(next,0) then ~1 else rows(n-1,source,output,iadd(finish,1),next) end

fun pair_valid(data: !BidiBrackets, cp: int): bool = let
  val first = bidi_bracket_info(data,cp)
  val second = bidi_bracket_info(data,first.paired)
in ieq(second.paired,cp) andalso
  (bidi_bracket_is_open(first.kind) andalso bidi_bracket_is_close(second.kind)
    orelse bidi_bracket_is_close(first.kind) andalso bidi_bracket_is_open(second.kind)) end

fun pairs_valid {n:nat} .<n>. (n: int(n), data: !BidiBrackets, i: int): bool =
  if n = 0 then true else let
    val+ BidiBrackets(output,count) = data
    val r = airlock_int(i)
    val cp = (if r < 0 then ~1 else if r >= count then ~1 else bufn_get32(output,3*r)): int
  in pair_valid(data,cp) andalso pairs_valid(n-1,data,iadd(i,1)) end

fun rejected(output: Buf): BracketLoad = let val () = buf_free(output) in BracketsRejected(@{failure=BracketData(),code=0}) end
(* Rows are checked against the buffer once; afterwards every lookup is proven. *)
fun indexed{n:nat}(output: Buf, count: int(n)): BracketLoad = let
  val [c:int] rows = buf_index_open(output)
in if bufn_capacity(rows) < 12*count then rejected(buf_index_close(rows)) else let
    val data = BidiBrackets(rows,count)
    val valid = pairs_valid(count,data,0)
  in if valid then BracketsLoaded(data) else let
      val () = bidi_brackets_dispose(data)
    in BracketsRejected(@{failure=BracketData(),code=0}) end end end
fun accept(output: Buf, count: int): BracketLoad =
  if ile(count,0) then rejected(output) else indexed(output,airlock_nat(count))

implement bidi_brackets_parse(source) = let
  val [c:int] output = buf_index_open(buf_make(imul(buf_len(source),12)))
  val count = rows(airlock_nat(iadd(buf_len(source),1)),source,output,0,0)
in accept(buf_index_close(output),count) end

implement bidi_brackets_load(path) = case+ text_file_read(path) of
  | ~TextFileError(code) => BracketsRejected(@{failure=BracketIo(),code=code})
  | ~TextFile(source) => let
      val result = bidi_brackets_parse(source)
      val () = buf_free(source)
    in result end
