#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "data_text/utf8/utf8_encoding.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "data_text/source/text_source.sats"
staload "search/results/search_results.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_file_cache.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/common/ui_common.sats"
macdef SEARCH_SNIPPET_BEFORE_BYTES = 80
macdef SEARCH_SNIPPET_AFTER_BYTES = 240
macdef SEARCH_VFS_PATH_CAPACITY_BYTES = 512
typedef ResultCursor = @{offset=int,line=int,lineStart=int}
(* Result words are written into buffers that were just grown to hold them: the
   word offset follows from the row (data), so each record is proven against
   the capacity once and its words are then written without further checks. *)
fun put_jump{c:nat}(jumps: !BufN(c),row: int,file: int,line: int,column: int): void = let
  val at=airlock_int(imul(row,SEARCH_JUMP_WORDS))
in if at >= 0 then (
    if 4*(at + 3) <= bufn_capacity(jumps) then let
      val ()=bufn_set32(jumps,at + SEARCH_JUMP_FILE,file)
      val ()=bufn_set32(jumps,at + SEARCH_JUMP_LINE,line)
    in bufn_set32(jumps,at + SEARCH_JUMP_COLUMN,column) end
    else anth_die_void())
  else anth_die_void() end
fun append_jump(jumps: &Buf >> _,row: int,file: int,line: int,column: int): void = let
  val at=imul(row,SEARCH_JUMP_WORDS)
  val ()=buf_ensure(jumps,imul(iadd(at,SEARCH_JUMP_WORDS),WORD32_BYTES))
  val ()=buf_index_var(jumps)
  val ()=put_jump(jumps,row,file,line,column)
  val ()=buf_unindex_var(jumps)
in buf_set_len(jumps,imul(iadd(at,SEARCH_JUMP_WORDS),WORD32_BYTES)) end
fun put_row{c:nat}(metadata: !BufN(c),row: int,match: int,offset: int,length: int,match_length: int): void = let
  val at=airlock_int(imul(row,SEARCH_RESULT_WORDS))
in if at >= 0 then (
    if 4*(at + 4) <= bufn_capacity(metadata) then let
      val ()=bufn_set32(metadata,at + SEARCH_RESULT_MATCH,match)
      val ()=bufn_set32(metadata,at + SEARCH_RESULT_TEXT,offset)
      val ()=bufn_set32(metadata,at + SEARCH_RESULT_LENGTH,length)
    in bufn_set32(metadata,at + SEARCH_RESULT_MATCH_LENGTH,match_length) end
    else anth_die_void())
  else anth_die_void() end
fun append_row(source: !Buf,start: int,finish: int,match: int,length: int,
  text: &Buf >> _,metadata: &Buf >> _,row: int): void = let
  val at=imul(row,SEARCH_RESULT_WORDS)
  val ()=buf_ensure(metadata,imul(iadd(at,SEARCH_RESULT_WORDS),WORD32_BYTES))
  val offset=buf_len(text)
  val ()=buf_index_var(metadata)
  val ()=put_row(metadata,row,match,offset,isub(finish,start),length)
  val ()=buf_unindex_var(metadata)
  val ()=buffer_append_range(text,source,start,finish)
in buf_set_len(metadata,imul(iadd(at,SEARCH_RESULT_WORDS),WORD32_BYTES)) end
fun put_header_count{c:nat}(metadata: !BufN(c),row: int,n: int): void = let
  val at=airlock_int(imul(row,SEARCH_RESULT_WORDS))
in if at >= 0 then (
    if 4*(at + 4) <= bufn_capacity(metadata) then bufn_set32(metadata,at + SEARCH_RESULT_MATCH_LENGTH,n)
    else anth_die_void())
  else anth_die_void() end
fun set_header_count(metadata: &Buf >> _,row: int,n: int): void = let
  val ()=buf_index_var(metadata)
  val ()=put_header_count(metadata,row,n)
in buf_unindex_var(metadata) end
(* A scan over the source copy: o + k <= c, so every byte read is in range. *)
fun cursor{c,o,k:nat | o + k <= c} .<k>. (left: int(k),source: !BufN(c),o: int(o),line: int,line_start: int): ResultCursor =
  if left = 0 then @{offset=o,line=line,lineStart=line_start} else let
    val newline=ieq(bufn_get(source,o),CHAR_LF)
  in cursor(left-1,source,o + 1,iadd(line,if newline then 1 else 0),if newline then o + 1 else line_start) end
fun cursor_to{c:nat}(source: !BufN(c),state: ResultCursor,at: int): ResultCursor = let
  val o=airlock_int(state.offset)
  val a=airlock_int(at)
in if o >= 0 then (
    if o <= a then (if a <= bufn_capacity(source) then cursor(a - o,source,o,state.line,state.lineStart) else state)
    else state)
  else state end
fun aligned_run{c,at,limit,k:nat | limit <= c} .<k>. (left: int(k),source: !BufN(c),at: int(at),limit: int(limit)): int =
  if left = 0 then at else if at >= limit then at else let val byte=bufn_get(source,at)
  in if ige(byte,128) andalso ile(byte,191) then aligned_run(left-1,source,at + 1,limit) else at end
fun aligned{c:nat}(left: int,source: !BufN(c),at: int,limit: int): int = let
  val a=airlock_int(at) val l=airlock_int(limit)
in if a >= 0 then (if l >= 0 then (if l <= bufn_capacity(source) then aligned_run(airlock_nat(left),source,a,l) else at) else at) else at end
fun snippet{c:nat}(source: !Buf,indexed: !BufN(c),state: ResultCursor,finish: int,text: &Buf >> _,metadata: &Buf >> _,row: int): void = let
  val length=buf_len(source)
  val raw_st=imax(0,isub(state.offset,SEARCH_SNIPPET_BEFORE_BYTES))
  val raw_en=imin(length,iadd(finish,SEARCH_SNIPPET_AFTER_BYTES))
  val start=aligned(UTF8_MAX_SEQUENCE_BYTES,indexed,raw_st,state.offset)
  val stop=aligned(UTF8_MAX_SEQUENCE_BYTES,indexed,raw_en,imin(length,iadd(raw_en,UTF8_MAX_SEQUENCE_BYTES)))
in append_row(source,start,stop,isub(state.offset,start),isub(imin(finish,stop),state.offset),text,metadata,row) end
(* Range i < n holds words 2i and 2i + 1; 8*n <= r is checked once by the caller. *)
fun emit_ranges{c,r,n,i:nat | 8*n <= r; i <= n} .<n-i>. (source: !Buf,indexed: !BufN(c),ranges: !BufN(r),n: int(n),i: int(i),file: int,state: ResultCursor,
  text: &Buf >> _,metadata: &Buf >> _,jumps: &Buf >> _,rows: &int >> _,emitted: int): int =
  if i >= n then emitted else if ige(rows,SEARCH_RESULT_LIMIT) then emitted else let
    val at=bufn_get32(ranges,2*i + LITERAL_RANGE_START)
    val finish=bufn_get32(ranges,2*i + LITERAL_RANGE_FINISH)
    val next=cursor_to(indexed,state,at)
    val ()=snippet(source,indexed,next,finish,text,metadata,rows)
    val ()=append_jump(jumps,rows,file,next.line,isub(at,next.lineStart)) val ()=rows := iadd(rows,1)
  in emit_ranges(source,indexed,ranges,n,i + 1,file,next,text,metadata,jumps,rows,iadd(emitted,1)) end
fun emit_checked{c,r:nat}(source: !Buf,indexed: !BufN(c),ranges: !BufN(r),count: int,file: int,
  text: &Buf >> _,metadata: &Buf >> _,jumps: &Buf >> _,rows: &int >> _): int = let
  val n=airlock_int(count)
in if n >= 0 then (
    if 8*n <= bufn_capacity(ranges) then emit_ranges(source,indexed,ranges,n,0,file,@{offset=0,line=0,lineStart=0},text,metadata,jumps,rows,0)
    else anth_die_int())
  else anth_die_int() end
fun append_collected{c,r:nat}(source: !Buf,indexed: !BufN(c),path: !Buf,ranges: !BufN(r),count: int,file: int,
  text: &Buf >> _,metadata: &Buf >> _,jumps: &Buf >> _,rows: &int >> _): SearchAppendResult =
  if ile(count,0) then @{matches=0,truncated=ilt(count,0)} else if ige(rows,isub(SEARCH_RESULT_LIMIT,1)) then @{matches=0,truncated=true}
  else let
    val header_row=rows
    val ()=append_row(path,0,buf_len(path),SEARCH_RESULT_FILE_HEADER,0,text,metadata,rows)
    val ()=append_jump(jumps,rows,file,0,0) val ()=rows := iadd(rows,1)
    val n=emit_checked(source,indexed,ranges,count,file,text,metadata,jumps,rows)
    val ()=set_header_count(metadata,header_row,n)
  in @{matches=n,truncated=ilt(n,count)} end
fun append_indexed(source: !Buf,path: !Buf,count: int,file: int,ranges: &Buf >> _,
  text: &Buf >> _,metadata: &Buf >> _,jumps: &Buf >> _,rows: &int >> _): SearchAppendResult = let
  val length=buf_len(source)
  var copy=buf_make(length)
  val ()=buf_append_at(copy,source,0,length)
  val ()=buf_index_var(copy)
  val ()=buf_index_var(ranges)
  val result=append_collected(source,copy,path,ranges,count,file,text,metadata,jumps,rows)
  val ()=buf_unindex_var(ranges)
  val ()=buf_unindex_var(copy)
  val ()=buf_free(copy)
in result end
implement search_append_matches(source,path,pattern,file,text,metadata,jumps,rows) = let
  var ranges=buf_make(0) val count=literal_collect(pattern,source,ranges,iadd(SEARCH_RESULT_LIMIT,1))
  val result=append_indexed(source,path,count,file,ranges,text,metadata,jumps,rows) val ()=buf_free(ranges)
in result end
fun effective_source(path: !Buf,shadow: !Buf): Option_vt(Buf) = let
  val effective=if igt(fs_size(buf_cstr(shadow)),0) then buf_cstr(shadow) else buf_cstr(path)
  val result=(if igt(fs_size(effective),LITERAL_SOURCE_LIMIT_BYTES) then None_vt() else case+ text_file_read(effective) of
    | ~TextFileError(code) => None_vt() | ~TextFile(source) => Some_vt(source)): Option_vt(Buf)
in result end
fun disk_source(path: !Buf): Option_vt(Buf) = let var shadow=buf_make(SEARCH_VFS_PATH_CAPACITY_BYTES)
  val ()=fs_vfs_buf(buf_cstr(path),shadow,isub(SEARCH_VFS_PATH_CAPACITY_BYTES,1))
  val result=effective_source(path,shadow) val ()=buf_free(shadow)
in result end
implement search_disk_source(path) = disk_source(path)
fun cached_effective(cache: &FileCache >> _,path: !Buf,shadow: !Buf): Option_vt(Buf) = let
  val effective=if igt(fs_size(buf_cstr(shadow)),0) then buf_cstr(shadow) else buf_cstr(path)
in search_file_cache_read(cache,effective,LITERAL_SOURCE_LIMIT_BYTES) end
implement search_cached_source(cache,path) = let var shadow=buf_make(SEARCH_VFS_PATH_CAPACITY_BYTES)
  val ()=fs_vfs_buf(buf_cstr(path),shadow,isub(SEARCH_VFS_PATH_CAPACITY_BYTES,1))
  val result=cached_effective(cache,path,shadow) val ()=buf_free(shadow)
in result end
fun read_source{n:nat}(path: !Buf,tabs: !TabList(n)): Option_vt(Buf) = let var text=buf_make(0)
  val found=tabs_copy_doc_text(tabs,path,text)
in if igt(found,0) then Some_vt(text) else let val ()=buf_free(text) in disk_source(path) end end
implement search_append_file(path,tabs,pattern,file,text,metadata,jumps,rows) =
  case+ read_source(path,tabs) of | ~None_vt() => @{matches=0,truncated=true}
  | ~Some_vt(source) => let val result=search_append_matches(source,path,pattern,file,text,metadata,jumps,rows)
    val ()=buf_free(source) in result end
