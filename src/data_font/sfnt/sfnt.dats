#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Initial allocation policy; capacities are measured in bytes. *)
macdef TABLES_DISJOINT_COUNTS_INITIAL_BYTES = 1024

staload "mem.sats"
staload "os/fs.sats"
staload "airlock.sats"
staload "data_text/source/text_source.sats"
staload "data_font/sfnt/sfnt.sats"
#include "foundation/nat_ix.hats"
#include "foundation/checked_ix.hats"

(* buf_peek answers [~1,255]: ~1 is a read outside the file. *)
fun join16 {h,l:int | h >= ~1; h < 256; l >= ~1; l < 256}(hi: int(h), lo: int(l)): [r:int | r >= ~1; r <= 65535] int(r) =
  if hi < 0 then ~1 else if lo < 0 then ~1 else hi * 256 + lo
implement sfnt_be16(b,p) = join16(buf_peek(b,p),buf_peek(b,iadd(p,1)))
implement sfnt_signed16(b,p) = let val v = sfnt_be16(b,p) in
  if v < 0 then SFNT_ABSENT16 else if v >= 32768 then v - 65536 else v end
implement sfnt_be32(b,p) = let val hi = sfnt_be16(b,p) in
  if hi < 0 then ~1 else if hi > 32767 then ~1 else let val lo = sfnt_be16(b,iadd(p,2)) in
    if lo < 0 then ~1 else hi * 65536 + lo end end

implement sfnt_contains(span,p,n) =
  ige(p,0) andalso ige(n,0) andalso ile(p,span.length)
  andalso ile(n,isub(span.length,p))

(* Encode the four ASCII bytes in network order without an opaque decimal tag. *)
fun table_tag(text: string): int =
  iadd(imul(iadd(imul(iadd(imul(c_str_byte(text,0),BYTE_RADIX),c_str_byte(text,1)),
    BYTE_RADIX),c_str_byte(text,2)),BYTE_RADIX),c_str_byte(text,3))

fun table_code_raw(t: SfntTable): int = case+ t of
  | TableHead() => table_tag("head") | TableHhea() => table_tag("hhea")
  | TableMaxp() => table_tag("maxp") | TableCmap() => table_tag("cmap")
  | TableLoca() => table_tag("loca") | TableGlyf() => table_tag("glyf")
  | TableHmtx() => table_tag("hmtx") | TableKern() => table_tag("kern")
  | TableGsub() => table_tag("GSUB") | TableGpos() => table_tag("GPOS")
  | TableGdef() => table_tag("GDEF")
  | TableCff() => table_tag("CFF ")

implement sfnt_table_code(t) = checked_nat("sfnt_table_code", table_code_raw(t))

fun table_span(b: !Buf, p: int): SfntSpan =
  @{offset=sfnt_be32(b,iadd(p,8)),length=sfnt_be32(b,iadd(p,12))}

fun directory_search {n:nat} .<n>. (
  n: int(n), b: !Buf, p: int, tag: int
): SfntOptional =
  if n = 0 then NoSfntTable() else let val current = sfnt_be32(b,p) in
    if ieq(current,tag) then HasSfntTable(table_span(b,p))
    else if igt(current,tag) then NoSfntTable()
    else directory_search(n-1,b,iadd(p,16),tag)
  end

fun sfnt_table_at {n:nat}(b: !Buf, dir_off: int, count: int(n), table: SfntTable): SfntOptional =
  directory_search(count,b,iadd(dir_off,12),sfnt_table_code(table))

(* A caller-supplied count is read once as a natural number; a negative one finds nothing and says so. *)
implement sfnt_table(b,count,table) = case+ nat_ix(count) of
  | ~Some_vt(n) => sfnt_table_at(b,0,n,table)
  | ~None_vt() => let
      val () = println!("event=sfnt_table status=rejected reason=negative_table_count")
    in NoSfntTable() end

fun span_disjoint_dir(span: SfntSpan, dir_off: int, dir_end: int): bool =
  ige(span.offset,dir_end) orelse ile(iadd(span.offset,span.length),dir_off)

fun span_valid(span: SfntSpan, length: int, floor: int, dir_off: int, dir_end: int): bool =
  ige(span.offset,floor) andalso ieq(imod(span.offset,4),0)
  andalso ile(span.offset,length) andalso ige(span.length,0)
  andalso ile(span.length,isub(length,span.offset))
  andalso span_disjoint_dir(span,dir_off,dir_end)

fun directory_valid {n:nat} .<n>. (
  n: int(n), b: !Buf, p: int, previous: int, floor: int, dir_off: int, dir_end: int
): bool =
  if n = 0 then true else let val tag = sfnt_be32(b,p) in
    if ile(tag,previous) orelse not(span_valid(table_span(b,p),buf_len(b),floor,dir_off,dir_end)) then false
    else directory_valid(n-1,b,iadd(p,16),tag,floor,dir_off,dir_end)
  end

(* The sort permutes table-record indices, n words per buffer (4*n <= c). The radix
   bucket is parsed once into [0,256) and the write position once into [0,n). *)
fun index_fill {c,n,i,r:nat | i+r == n; 4*n <= c} .<r>. (r: int(r), indices: !BufN(c), count: int(n), i: int(i)): void =
  if r = 0 then () else let val () = bufn_set32(indices,i,i) in index_fill(r-1,indices,count,i+1) end

fun offset_bucket(b: !Buf, rec_off: int, index: int, divisor: int): int =
  imod(idiv(sfnt_be32(b,iadd(iadd(rec_off,8),imul(index,16))),divisor),256)

(* A bucket outside [0,256) is a directory the checks above should have rejected: it rejects here too (false). *)
fun radix_count {c1,c2,n,i,r:nat | i+r == n; 4*n <= c1; 1024 <= c2} .<r>. (
  r: int(r), b: !Buf, rec_off: int, indices: !BufN(c1), count: int(n), counts: !BufN(c2), i: int(i), divisor: int
): bool =
  if r = 0 then true else let
    val k = airlock_int(offset_bucket(b,rec_off,bufn_get32(indices,i),divisor))
  in
    if k >= 0 then (
      if k < 256 then let
        val () = bufn_set32(counts,k,iadd(bufn_get32(counts,k),1))
      in radix_count(r-1,b,rec_off,indices,count,counts,i+1,divisor) end
      else false
    ) else false
  end

fun radix_prefix {c:nat | 1024 <= c}{i,r:nat | i+r == 256} .<r>. (r: int(r), counts: !BufN(c), i: int(i), total: int): void =
  if r = 0 then () else let
    val count = bufn_get32(counts,i)
    val () = bufn_set32(counts,i,total)
  in radix_prefix(r-1,counts,i+1,iadd(total,count)) end

fun radix_scatter {c1,c2,c3,n,i,r:nat | i+r == n; 4*n <= c1; 4*n <= c2; 1024 <= c3} .<r>. (
  r: int(r), b: !Buf, rec_off: int, input: !BufN(c1), output: !BufN(c2), count: int(n), counts: !BufN(c3), i: int(i), divisor: int
): bool =
  if r = 0 then true else let
    val index = bufn_get32(input,i)
    val k = airlock_int(offset_bucket(b,rec_off,index,divisor))
  in
    if k >= 0 then (
      if k < 256 then let
        val at = airlock_int(bufn_get32(counts,k))
      in
        if at >= 0 then (
          if at < count then let
            val () = bufn_set32(output,at,index)
            val () = bufn_set32(counts,k,iadd(at,1))
          in radix_scatter(r-1,b,rec_off,input,output,count,counts,i+1,divisor) end
          else false
        ) else false
      end else false
    ) else false
  end

fun counts_zero {c:nat | 1024 <= c}{i,r:nat | i+r == 256} .<r>. (r: int(r), counts: !BufN(c), i: int(i)): void =
  if r = 0 then () else let val () = bufn_set32(counts,i,0) in counts_zero(r-1,counts,i+1) end

fun radix_passes {c1,c2,c3,n,p:nat | 4*n <= c1; 4*n <= c2; 1024 <= c3} .<p>. (
  p: int(p), b: !Buf, rec_off: int, input: !BufN(c1), output: !BufN(c2), counts: !BufN(c3), count: int(n), divisor: int
): bool =
  if p = 0 then true else let
    val () = counts_zero(256,counts,0)
  in
    if radix_count(count,b,rec_off,input,count,counts,0,divisor) then let
      val () = radix_prefix(256,counts,0,0)
    in
      if radix_scatter(count,b,rec_off,input,output,count,counts,0,divisor) then let
        val next = if p = 1 then divisor else imul(divisor,256)
      in radix_passes(p-1,b,rec_off,output,input,counts,count,next) end
      else false
    end else false
  end

fun disjoint_ranges {c,n,i,r:nat | i+r == n; 4*n <= c} .<r>. (
  r: int(r), b: !Buf, rec_off: int, sorted: !BufN(c), count: int(n), i: int(i), previous_end: int
): bool =
  if r = 0 then true else let
    val span = table_span(b,iadd(rec_off,imul(bufn_get32(sorted,i),16)))
  in if ieq(span.length,0) then disjoint_ranges(r-1,b,rec_off,sorted,count,i+1,previous_end)
    else if ilt(span.offset,previous_end) then false
    else disjoint_ranges(r-1,b,rec_off,sorted,count,i+1,iadd(span.offset,span.length)) end

(* n words; one spare byte keeps an empty table allocated. *)
fun words_store {n:nat}(n: int(n)): [c:nat | 4*n <= c] BufN(c) =
  if n = 0 then bufn_make(1) else bufn_make(4*n)

fun tables_disjoint {n:nat}(b: !Buf, rec_off: int, count: int(n)): bool = let
  val indices = words_store(count)
  val scratch = words_store(count)
  val counts = bufn_make(TABLES_DISJOINT_COUNTS_INITIAL_BYTES)
  val () = index_fill(count,indices,count,0)
  val sorted = radix_passes(4,b,rec_off,indices,scratch,counts,count,1)
  val disjoint = disjoint_ranges(count,b,rec_off,indices,count,0,0)
  val result = sorted andalso disjoint
  val () = bufn_free(indices)
  val () = bufn_free(scratch)
  val () = bufn_free(counts)
in result end

(* The table count of the directory at dir_off, read once where a directory is entered.
   None: the 12-byte header is not inside the file or the count is unreadable; it is logged
   and the caller rejects the font with its directory error. *)
fun directory_count(b: !Buf, dir_off: int): Option_vt([n:nat] int(n)) =
  if ilt(dir_off,0) orelse igt(iadd(dir_off,12),buf_len(b)) then let
    val () = println!("event=sfnt_parse status=rejected reason=directory_header_outside_file")
  in None_vt() end
  else case+ nat_ix(sfnt_be16(b,iadd(dir_off,4))) of
    | ~Some_vt(n) => Some_vt(n)
    | ~None_vt() => let
        val () = println!("event=sfnt_parse status=rejected reason=unreadable_table_count")
      in None_vt() end

(* Header, record bounds, tag order, offsets, lengths and overlaps, all before any table is read. *)
fun directory_checked {n:nat}(n: int(n), b: !Buf, dir_off: int, floor: int): bool = let
  val rec_off = iadd(dir_off,12)
  val dir_end = iadd(rec_off,imul(n,16))
in igt(n,0) andalso ige(buf_len(b),dir_end)
    andalso directory_valid(n,b,rec_off,0,floor,dir_off,dir_end)
    andalso tables_disjoint(b,rec_off,n) end

fun sfnt_container_valid(ver: int): bool =
  ieq(ver,WORD16_MODULUS) orelse ieq(ver,1953658213) orelse ieq(ver,table_tag("OTTO"))

fun outline_kind_of(ver: int): SfntOutlineKind =
  if ieq(ver,table_tag("OTTO")) then OutlineCff() else OutlineTrueType()

#include "data_font/sfnt/private/cff_parse.hats"
#include "data_font/sfnt/private/ttc_parse.hats"

fun present_size(table: SfntOptional, size: int): bool = case+ table of
  | ~NoSfntTable() => false | ~HasSfntTable(span) => ige(span.length,size)

fun table_offset(table: SfntOptional): int = case+ table of
  | ~NoSfntTable() => ~1 | ~HasSfntTable(span) => span.offset

fun required_tables {n:nat}(b: !Buf, dir_off: int, n: int(n), outline: SfntOutlineKind): bool = let
  val base_ok = present_size(sfnt_table_at(b,dir_off,n,TableHead()),54)
    andalso present_size(sfnt_table_at(b,dir_off,n,TableHhea()),36)
    andalso present_size(sfnt_table_at(b,dir_off,n,TableCmap()),4)
    andalso present_size(sfnt_table_at(b,dir_off,n,TableHmtx()),4)
in case+ outline of
  | OutlineTrueType() => base_ok
      andalso present_size(sfnt_table_at(b,dir_off,n,TableMaxp()),32)
      andalso present_size(sfnt_table_at(b,dir_off,n,TableLoca()),2)
      andalso present_size(sfnt_table_at(b,dir_off,n,TableGlyf()),0)
  | OutlineCff() => base_ok
      andalso present_size(sfnt_table_at(b,dir_off,n,TableMaxp()),6)
      andalso present_size(sfnt_table_at(b,dir_off,n,TableCff()),4)
end

fun maxp_version_ok(ver: int, outline: SfntOutlineKind): bool = case+ outline of
  | OutlineTrueType() => ieq(ver,WORD16_MODULUS)
  | OutlineCff() => ieq(ver,20480)

fun metrics_valid {n:nat}(b: !Buf, dir_off: int, n: int(n), outline: SfntOutlineKind): bool = let
  val h = table_offset(sfnt_table_at(b,dir_off,n,TableHead()))
  val a = table_offset(sfnt_table_at(b,dir_off,n,TableHhea()))
  val m = table_offset(sfnt_table_at(b,dir_off,n,TableMaxp()))
  val units = sfnt_be16(b,iadd(h,18))
  val fmt = sfnt_signed16(b,iadd(h,50))
  val glyphs = sfnt_be16(b,iadd(m,4))
  val hm = sfnt_be16(b,iadd(a,34))
  val bytes = iadd(imul(hm,4),imul(isub(glyphs,hm),2))
in ieq(sfnt_be32(b,iadd(h,12)),1594834165)
  andalso ige(units,16) andalso ile(units,16384)
  andalso (ieq(fmt,0) orelse ieq(fmt,1))
  andalso ieq(sfnt_signed16(b,iadd(a,32)),0)
  andalso maxp_version_ok(sfnt_be32(b,m),outline)
  andalso igt(hm,0) andalso ile(hm,glyphs)
  andalso present_size(sfnt_table_at(b,dir_off,n,TableHmtx()),bytes) end

fun optional_span(table: SfntOptional): SfntSpan = case+ table of
  | ~HasSfntTable(span) => span | ~NoSfntTable() => @{offset=0,length=0}

fun loca_value(b: !Buf, span: SfntSpan, long: bool, i: int): int =
  if long then sfnt_be32(b,iadd(span.offset,imul(i,4)))
  else imul(sfnt_be16(b,iadd(span.offset,imul(i,2))),2)

fun loca_check {n:nat} .<n>. (
  n: int(n), b: !Buf, span: SfntSpan, long: bool, i: int, previous: int, limit: int
): bool =
  if n = 0 then true else let val at = loca_value(b,span,long,i) in
    if ilt(at,previous) orelse igt(at,limit) then false
    else loca_check(n-1,b,span,long,iadd(i,1),at,limit)
  end

fun ttf_locations_valid {n:nat}(b: !Buf, dir_off: int, n: int(n)): bool = let
  val head = table_offset(sfnt_table_at(b,dir_off,n,TableHead()))
  val maxp = table_offset(sfnt_table_at(b,dir_off,n,TableMaxp()))
  val count = sfnt_be16(b,iadd(maxp,4)) + 1 (* >= 0: sfnt_be16 answers at least ~1 *)
  val long = ieq(sfnt_signed16(b,iadd(head,50)),1)
  val loca = optional_span(sfnt_table_at(b,dir_off,n,TableLoca()))
  val glyf = optional_span(sfnt_table_at(b,dir_off,n,TableGlyf()))
in ige(loca.length,imul(count,if long then 4 else 2))
  andalso loca_check(count,b,loca,long,0,0,glyf.length) end

fun cff_locations_valid {n:nat}(b: &Buf, dir_off: int, n: int(n)): bool = let
  val maxp = table_offset(sfnt_table_at(b,dir_off,n,TableMaxp()))
  val glyphs = sfnt_be16(b,iadd(maxp,4))
  val cff = optional_span(sfnt_table_at(b,dir_off,n,TableCff()))
  val () = buf_index_var(b)
  val ctx = cff_build_ctx(b,cff,glyphs)
  val () = buf_unindex_var(b)
in ctx.valid end

fun locations_valid {n:nat}(b: &Buf, dir_off: int, n: int(n), outline: SfntOutlineKind): bool = case+ outline of
  | OutlineTrueType() => ttf_locations_valid(b,dir_off,n)
  | OutlineCff() => cff_locations_valid(b,dir_off,n)

typedef cmap_candidate = @{span=SfntSpan,format=int,score=int}

fun cmap_encoding_score(platform: int, encoding: int, format: int): int =
  if ieq(format,12) then (
    if ieq(platform,3) andalso ieq(encoding,10) then 4
    else if ieq(platform,0) andalso ieq(encoding,4) then 3 else 0)
  else if ieq(format,4) then (
    if ieq(platform,3) andalso ieq(encoding,1) then 2
    else if ieq(platform,0) andalso ile(encoding,3) then 1 else 0)
  else 0

fun cmap_candidate_at(b: !Buf, cmap: SfntSpan, p: int): cmap_candidate = let
  val off = sfnt_be32(b,iadd(p,4))
  val exists = sfnt_contains(cmap,off,4)
  val at = if exists then iadd(cmap.offset,off) else cmap.offset
  val fmt = if exists then sfnt_be16(b,at) else 0
  val wide = ieq(fmt,12) andalso sfnt_contains(cmap,off,16)
  val len = if wide then sfnt_be32(b,iadd(at,4)) else sfnt_be16(b,iadd(at,2))
  val ok = exists andalso sfnt_contains(cmap,off,len)
  val score = if ok then cmap_encoding_score(sfnt_be16(b,p),sfnt_be16(b,iadd(p,2)),fmt) else ~1
in @{span= @{offset=at,length=len},format=fmt,score=score} end

fun cmap_choose {n:nat} .<n>. (
  n: int(n), b: !Buf, cmap: SfntSpan, p: int, best: cmap_candidate
): cmap_candidate =
  if n = 0 then best else let val candidate = cmap_candidate_at(b,cmap,p) in
    if ilt(candidate.score,0) then candidate
    else cmap_choose(n-1,b,cmap,iadd(p,8),
      if igt(candidate.score,best.score) then candidate else best)
  end

fun cmap_selection(b: !Buf, cmap: SfntSpan): cmap_candidate = let
  val n = sfnt_be16(b,iadd(cmap.offset,2))
  val none = @{span=cmap,format=0,score=0}
in if n < 0 then none (* unreadable count: no candidate, the font is rejected as having no usable cmap *)
  else if not(ieq(sfnt_be16(b,cmap.offset),0)) orelse not(sfnt_contains(cmap,4,imul(n,8)))
  then none else cmap_choose(n,b,cmap,iadd(cmap.offset,4),none) end

fun cmap4_gid(b: !Buf, span: SfntSpan, segs: int, i: int, cp: int): int = let
  val start = sfnt_be16(b,iadd(span.offset,iadd(16,imul(iadd(segs,i),2))))
  val delta = sfnt_be16(b,iadd(span.offset,iadd(16,imul(iadd(imul(segs,2),i),2))))
  val at = iadd(span.offset,iadd(16,imul(iadd(imul(segs,3),i),2)))
  val range = sfnt_be16(b,at)
  val word = if ieq(range,0) then cp else sfnt_be16(b,iadd(at,iadd(range,imul(isub(cp,start),2))))
in if ine(range,0) andalso ieq(word,0) then 0 else imod(iadd(word,delta),WORD16_MODULUS) end

fun cmap4_codes {n:nat} .<n>. (
  n: int(n), b: !Buf, span: SfntSpan, segs: int, i: int, cp: int, glyphs: int
): bool =
  if n = 0 then true else if ige(cmap4_gid(b,span,segs,i,cp),glyphs) then false
  else cmap4_codes(n-1,b,span,segs,i,iadd(cp,1),glyphs)

fun cmap4_segment_valid(b: !Buf, span: SfntSpan, segs: int, i: int, previous: int, glyphs: int): bool = let
  val finish = sfnt_be16(b,iadd(span.offset,iadd(14,imul(i,2))))
  val start = sfnt_be16(b,iadd(span.offset,iadd(16,imul(iadd(segs,i),2))))
  val at = iadd(16,imul(iadd(imul(segs,3),i),2))
  val range = sfnt_be16(b,iadd(span.offset,at))
  val bytes = imul(iadd(isub(finish,start),1),2)
in if not(igt(start,previous)) then false
  else if finish < start then false
  else if not(ieq(range,0) orelse (ieq(imod(range,2),0)
    andalso ige(iadd(at,range),iadd(16,imul(segs,8)))
    andalso sfnt_contains(span,iadd(at,range),bytes))) then false
  else cmap4_codes(finish - start + 1,b,span,segs,i,start,glyphs) end

fun cmap4_segments {n:nat} .<n>. (
  n: int(n), b: !Buf, span: SfntSpan, segs: int, i: int, previous: int, glyphs: int
): bool =
  if n = 0 then ieq(previous,WORD16_MAX_VALUE)
  else if not(cmap4_segment_valid(b,span,segs,i,previous,glyphs)) then false
  else cmap4_segments(n-1,b,span,segs,iadd(i,1),
    sfnt_be16(b,iadd(span.offset,iadd(14,imul(i,2)))),glyphs)

fun cmap4_valid(b: !Buf, span: SfntSpan, glyphs: int): bool = let
  val doubled = sfnt_be16(b,iadd(span.offset,6))
  val segs = airlock_int(idiv(doubled,2))
in if segs <= 0 then false (* no segments (or an unreadable count) is not a cmap *)
  else ige(span.length,16) andalso ieq(imod(doubled,2),0)
  andalso sfnt_contains(span,16,imul(segs,8))
  andalso ieq(sfnt_be16(b,iadd(span.offset,iadd(14,doubled))),0)
  andalso cmap4_segments(segs,b,span,segs,0,~1,glyphs) end

fun cmap12_groups {n:nat} .<n>. (
  n: int(n), b: !Buf, p: int, previous: int, glyphs: int
): bool =
  if n = 0 then true else let
    val start = sfnt_be32(b,p)
    val finish = sfnt_be32(b,iadd(p,4))
    val gid = sfnt_be32(b,iadd(p,8))
  in if ile(start,previous) orelse ilt(finish,start) orelse igt(finish,UNICODE_MAX_SCALAR)
    orelse ilt(gid,0) orelse ige(gid,glyphs) orelse ige(isub(finish,start),isub(glyphs,gid)) then false
    else cmap12_groups(n-1,b,iadd(p,12),finish,glyphs) end

fun cmap12_valid(b: !Buf, span: SfntSpan, glyphs: int): bool = let
  val n = sfnt_be32(b,iadd(span.offset,12))
in if n < 0 then false (* unreadable group count *)
  else ige(span.length,16) andalso ieq(sfnt_be16(b,iadd(span.offset,2)),0)
  andalso ile(n,idiv(isub(span.length,16),12))
  andalso cmap12_groups(n,b,iadd(span.offset,16),~1,glyphs) end

fun character_map {n:nat}(b: !Buf, dir_off: int, n: int(n), glyphs: int): Option_vt(SfntCmap) = let
  val selected = cmap_selection(b,optional_span(sfnt_table_at(b,dir_off,n,TableCmap())))
  val span = selected.span
in if ile(selected.score,0) then None_vt()
  else if ieq(selected.format,4) andalso cmap4_valid(b,span,glyphs)
    then Some_vt(@{kind=CmapSegmented(),span=span,count=idiv(sfnt_be16(b,iadd(span.offset,6)),2)})
  else if ieq(selected.format,12) andalso cmap12_valid(b,span,glyphs)
    then Some_vt(@{kind=CmapGrouped(),span=span,count=sfnt_be32(b,iadd(span.offset,12))})
  else None_vt() end

fun build_info {n:nat}(b: !Buf, dir_off: int, n: int(n), outline: SfntOutlineKind, cmap: SfntCmap): SfntInfo = let
  val h = table_offset(sfnt_table_at(b,dir_off,n,TableHead()))
  val a = table_offset(sfnt_table_at(b,dir_off,n,TableHhea()))
  val m = table_offset(sfnt_table_at(b,dir_off,n,TableMaxp()))
in @{tables=n,units=sfnt_be16(b,iadd(h,18)),
  ascender=sfnt_signed16(b,iadd(a,4)),descender=sfnt_signed16(b,iadd(a,6)),line_gap=sfnt_signed16(b,iadd(a,8)),
  glyphs=sfnt_be16(b,iadd(m,4)),hmetrics=sfnt_be16(b,iadd(a,34)),long_loca=ieq(sfnt_signed16(b,iadd(h,50)),1),
  outline=outline,
  glyf=optional_span(sfnt_table_at(b,dir_off,n,TableGlyf())),
  loca=optional_span(sfnt_table_at(b,dir_off,n,TableLoca())),
  cff=optional_span(sfnt_table_at(b,dir_off,n,TableCff())),
  hmtx=optional_span(sfnt_table_at(b,dir_off,n,TableHmtx())),cmap=cmap} end

fun parse_static {n:nat}(b: &Buf, dir_off: int, n: int(n), outline: SfntOutlineKind): SfntParsed =
  if not(required_tables(b,dir_off,n,outline)) then InvalidSfnt(SfntOutline())
  else if not(metrics_valid(b,dir_off,n,outline)) then InvalidSfnt(SfntMetrics())
  else if not(locations_valid(b,dir_off,n,outline)) then InvalidSfnt(SfntLocations())
  else let val m = table_offset(sfnt_table_at(b,dir_off,n,TableMaxp()))
    val glyphs = sfnt_be16(b,iadd(m,4)) in
    case+ character_map(b,dir_off,n,glyphs) of
    | ~None_vt() => InvalidSfnt(SfntCharacterMap())
    | ~Some_vt(cmap) => ValidSfnt(build_info(b,dir_off,n,outline,cmap)) end

fun parse_face_at(b: &Buf, dir_off: int, floor: int): SfntParsed = let
  val ver = sfnt_be32(b,dir_off)
in
  if not(sfnt_container_valid(ver)) then InvalidSfnt(SfntContainer())
  else case+ directory_count(b,dir_off) of
    | ~None_vt() => InvalidSfnt(SfntDirectory())
    | ~Some_vt(n) =>
        if directory_checked(n,b,dir_off,floor) then parse_static(b,dir_off,n,outline_kind_of(ver))
        else let
          val () = println!("event=sfnt_parse status=rejected reason=directory_invalid")
        in InvalidSfnt(SfntDirectory()) end
end

fun parse_ttc(b: &Buf): SfntParsed = let
  val ends = ttc_hdr_end(b)
  val dir_off = ttc_face0_dir(b)
in
  if ilt(ends,0) orelse ilt(dir_off,0) then InvalidSfnt(SfntDirectory())
  else parse_face_at(b,dir_off,ends)
end

implement sfnt_parse(b) =
  if ilt(buf_len(b),12) then InvalidSfnt(SfntDirectory())
  else if ieq(sfnt_be32(b,0),table_tag("ttcf")) then parse_ttc(b)
  else if not(sfnt_container_valid(sfnt_be32(b,0))) then InvalidSfnt(SfntContainer())
  else let val tables = sfnt_be16(b,4) in parse_face_at(b,0,iadd(12,imul(tables,16))) end

fun open_parsed(b0: Buf): SfntLoaded = let var b = b0 in case+ sfnt_parse(b) of
  | ~ValidSfnt(info) => LoadedSfnt(SfntFace(b,info))
  | ~InvalidSfnt(error) => let val () = buf_free(b) in RejectedSfnt(error) end end

implement sfnt_open_buffer(b) =
  if ige(buf_len(b),4) andalso ieq(sfnt_be32(b,0),table_tag("ttcf")) then (
    case+ ttc_unpack_face0(b) of
    | ~Some_vt(standalone) => let val () = buf_free(b) in open_parsed(standalone) end
    | ~None_vt() => open_parsed(b)
  ) else open_parsed(b)

implement sfnt_open(path) = case+ text_file_read(path) of
  | ~TextFileError(code) => RejectedSfnt(SfntIo(code))
  | ~TextFile(b) => sfnt_open_buffer(b)

implement sfnt_dispose(face) = let val+ ~SfntFace(b,info) = face in buf_free(b) end
implement sfnt_info(face) = let val+ SfntFace(b,info) = face in info end


fun cmap4_search {n:nat} .<n>. (
  n: int(n), b: !Buf, span: SfntSpan, segs: int, cp: int, lo: int, hi: int
): int =
  if ige(lo,hi) then 0 else if n = 0 then 0 else let
    val mid = iadd(lo,idiv(isub(hi,lo),2))
    val endcp = sfnt_be16(b,iadd(span.offset,iadd(14,imul(mid,2))))
    val startcp = sfnt_be16(b,iadd(span.offset,iadd(16,imul(iadd(segs,mid),2))))
  in if igt(cp,endcp) then cmap4_search(n-1,b,span,segs,cp,iadd(mid,1),hi)
    else if ilt(cp,startcp) then cmap4_search(n-1,b,span,segs,cp,lo,mid)
    else cmap4_gid(b,span,segs,mid,cp) end

fun cmap12_search {n:nat} .<n>. (
  n: int(n), b: !Buf, span: SfntSpan, cp: int, lo: int, hi: int
): int =
  if ige(lo,hi) then 0 else if n = 0 then 0 else let
    val mid = iadd(lo,idiv(isub(hi,lo),2))
    val at = iadd(span.offset,iadd(16,imul(mid,12)))
    val start = sfnt_be32(b,at)
    val finish = sfnt_be32(b,iadd(at,4))
  in if ilt(cp,start) then cmap12_search(n-1,b,span,cp,lo,mid)
    else if igt(cp,finish) then cmap12_search(n-1,b,span,cp,iadd(mid,1),hi)
    else iadd(sfnt_be32(b,iadd(at,8)),isub(cp,start)) end

(* The count was checked when the font was parsed, so a negative one means a hand-built SfntInfo:
   the lookup finds no glyph and says so (never reached for a parsed face). *)
fun cmap_count_rejected(): int = let
  val () = println!("event=sfnt_map status=rejected reason=negative_cmap_count")
in 0 end

fun map_raw(b: !Buf, info: SfntInfo, cp: int): int =
  if ilt(cp,0) orelse igt(cp,UNICODE_MAX_SCALAR) orelse (ige(cp,UNICODE_SURROGATE_START) andalso ile(cp,57343)) then 0
  else let val map=info.cmap val n=map.count in case+ map.kind of
  | CmapSegmented() => if igt(cp,WORD16_MAX_VALUE) then 0 else let val k = airlock_int(iadd(n,1)) in
      if k >= 0 then cmap4_search(k,b,map.span,n,cp,0,n) else cmap_count_rejected() end
  | CmapGrouped() => let val k = airlock_int(iadd(n,1)) in
      if k >= 0 then cmap12_search(k,b,map.span,cp,0,n) else cmap_count_rejected() end end

implement sfnt_metadata_empty() = let
  val empty: SfntSpan= @{offset=0,length=0}
  val cmap: SfntCmap= @{kind=CmapSegmented(),span=empty,count=0}
  val info: SfntInfo= @{tables=0,units=0,ascender=0,descender=0,line_gap=0,
    glyphs=0,hmetrics=0,long_loca=false,outline=OutlineTrueType(),
    glyf=empty,loca=empty,cff=empty,hmtx=empty,cmap=cmap}
in @{present=false,info=info} end


implement sfnt_metrics(b,info,gid) =
  if ilt(gid,0) orelse ige(gid,info.glyphs) then @{advance=0,bearing=0}
  else let
    val h = imin(gid,isub(info.hmetrics,1))
    val advance = sfnt_be16(b,iadd(info.hmtx.offset,imul(h,4)))
    val bp = if ilt(gid,info.hmetrics) then iadd(imul(gid,4),2)
      else iadd(imul(info.hmetrics,4),imul(isub(gid,info.hmetrics),2))
  in @{advance=advance,bearing=sfnt_signed16(b,iadd(info.hmtx.offset,bp))} end

implement sfnt_map(b,info,cp) = checked_nat("sfnt_map", map_raw(b,info,cp))
implement sfnt_glyph(face,cp) = let val+ SfntFace(b,info) = face in sfnt_map(b,info,cp) end
implement sfnt_glyph_metrics(face,gid) = let val+ SfntFace(b,info) = face in sfnt_metrics(b,info,gid) end
