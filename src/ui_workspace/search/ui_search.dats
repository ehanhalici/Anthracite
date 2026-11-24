#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Initial allocation policy; capacities are measured in bytes. *)
macdef REFRESH_SEARCH_IXF_INITIAL_BYTES = 64
macdef REFRESH_SEARCH_IXS_INITIAL_BYTES = 64
macdef REFRESH_SEARCH_IXP_INITIAL_BYTES = 64
macdef REFRESH_SEARCH_IXB_INITIAL_BYTES = 64
macdef REFRESH_SEARCH_HJUMP_INITIAL_BYTES = 64


staload "mem.sats"
staload "flag.sats"
staload "os/fs.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_draw.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/search/ui_search.sats"
staload "airlock.sats"
staload "os/diag.sats"
staload "data_ast/document/doc.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "search/ix_store.sats"
staload "search/ix_fold.sats"
staload "search/ix_query.sats"
staload "search/ix_build.sats"
staload "search/ix_match.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_results.sats"
staload "core_runtime/text_engine_startup.sats"
staload "search/parallel/search_parallel.sats"
staload "core_runtime/workers.sats"

implement search_case_map_path(path) = let
  val location=workspace_text_location()
  val ()=buffer_append_string(path,location.generated)
in buffer_append_string(path,"/search-case-map.bin") end
implement literal_pattern_open_default(query) = let
  var path=buf_make(0) val ()=search_case_map_path(path)
  val result=literal_pattern_open(query,buffer_c_string(path)) val ()=buf_free(path)
in result end



fun refresh_files{n,k,i:nat | i + k <= n} .<k>. (left: int(k),files: !IxFilesOf(n),paths: !Buf,pattern: !LiteralPattern,tabs: !Tabs,
  file: int(i),hits: &Buf >> _,meta: &Buf >> _,jumps: &Buf >> _,rows: &int >> _): void =
  if left = 0 then () else if ige(rows,SEARCH_RESULT_LIMIT) then () else let
    val off=ix_file_get(files,file,IX_F_PATHOFF) val length=ix_file_get(files,file,IX_F_PATHLEN)
    var path=buf_make(length) val ()=buffer_append_range(path,paths,off,iadd(off,length))
    val result=search_append_file(path,tabs,pattern,file,hits,meta,jumps,rows) val ()=buf_free(path)
  in refresh_files(left-1,files,paths,pattern,tabs,file+1,hits,meta,jumps,rows) end
macdef SEARCH_PARALLEL_POLL_MICROSECONDS = 50
macdef SEARCH_PARALLEL_POLL_LIMIT = 2000000
(* Waits for the workers (bounded: about 100 s), merging as chunks finish. *)
fun refresh_parallel{n:nat} .<n>. (left: int(n),files: !IxFiles,paths: !Buf,query: !Buf,map: !Buf,tabs: !Tabs,
  pattern: !LiteralPattern,hits: &Buf >> _,meta: &Buf >> _,jumps: &Buf >> _,rows: &int >> _): void =
  if left = 0 then search_parallel_cancel() else let
    val step=search_parallel_step(files,paths,query,map,tabs,pattern,hits,meta,jumps,rows)
  in if step.done then () else let val _=os_pause_microseconds(SEARCH_PARALLEL_POLL_MICROSECONDS)
    in refresh_parallel(left-1,files,paths,query,map,tabs,pattern,hits,meta,jumps,rows) end end
fun settle{n:nat} .<n>. (left: int(n)): void =
  if left = 0 then () else if ile(search_inflight(),0) then () else let
    val ()=search_parallel_settle() val _=os_pause_microseconds(SEARCH_PARALLEL_POLL_MICROSECONDS)
  in settle(left-1) end
fun refresh_all{nf:nat}(files: !IxFilesOf(nf),paths: !Buf,query: !Buf,tabs: !Tabs,pattern: !LiteralPattern,
  hits: &Buf >> _,meta: &Buf >> _,jumps: &Buf >> _,rows: &int >> _): void =
  if search_parallel_available() then let
    var map=buf_make(0) val ()=search_case_map_path(map)
    val ()=search_parallel_begin(files)
    val ()=refresh_parallel(SEARCH_PARALLEL_POLL_LIMIT,files,paths,query,map,tabs,pattern,hits,meta,jumps,rows)
    (* A run cut short by the row limit still has chunks on workers: wait for
       them so this call returns with nothing of its own left in flight. *)
    val ()=settle(SEARCH_PARALLEL_POLL_LIMIT)
  in buf_free(map) end
  else refresh_files(ix_file_count(files),files,paths,pattern,tabs,0,hits,meta,jumps,rows)
fun refresh_pattern(pattern: LiteralPattern,query: !Buf,vault: !Buf,hits: &Buf >> _,meta: &Buf >> _,rows: &int >> _): void = let
  var files: IxFiles=ix_files_make() var paths=buf_make(0) var jumps=buf_make(0) var truncated: int=0
  val ()=ix_walk_vault(vault,files,paths,truncated) val tabs=TNil()
  val ()=refresh_all(files,paths,query,tabs,pattern,hits,meta,jumps,rows)
  val ()=tabs_free(tabs) val ()=literal_pattern_free(pattern)
  val ()=ix_files_free(files) val ()=buf_free(paths)
in buf_free(jumps) end
implement refresh_search(vault,q,hits,meta,rows) = let
  val ()=buffer_clear(hits) val ()=buffer_clear(meta) val ()=rows := 0
in if ieq(buf_len(q),0) then () else case+ literal_pattern_open_default(q) of
  | ~None_vt() => () | ~Some_vt(pattern) => refresh_pattern(pattern,q,vault,hits,meta,rows) end

implement search_dir(path, q, hits, hmeta, hn, depth) =
  refresh_search(path, q, hits, hmeta, hn)

(* hmeta holds n whole rows of SEARCH_RESULT_WORDS = 4 words (16 bytes) within its capacity c, so
   row r < n and its words are proven. The header of the file a row belongs to is the nearest row
   at or above it whose match word is negative; ~1 when there is none. *)
fun hit_head_run{c,k:nat | 16*(k+1) <= c} .<k>. (hmeta: !BufN(c), r: int(k)): [h:int | h >= ~1; h <= k] int(h) =
  if ilt(bufn_get32(hmeta, 4*r), 0) then r
  else if r = 0 then ~1
  else hit_head_run(hmeta, r - 1)

fun hit_rows{c:nat}(hmeta: !BufN(c)): [n:nat | 16*n <= c] int(n) = ndiv_g1int_int1(bufn_len(hmeta), 16)

fun hit_copy_file{c:nat}(hmeta: !BufN(c), hits: !Buf, row: int, dst: &Buf >> _): bool = let
  val n = hit_rows(hmeta)
  val r = airlock_int(row)
in
  if r >= 0 then (if r < n then let
    val head = hit_head_run(hmeta, r)
  in
    if head >= 0 then let
      val off = bufn_get32(hmeta, 4*head + 1)
      val len = bufn_get32(hmeta, 4*head + 2)
      val () = buffer_append_range(dst, hits, off, iadd(off, len))
    in true end else false
  end else false) else false
end

(* True when row names a hit whose file header was found and copied into dst; dst is empty otherwise. *)
implement find_hit_file(hmeta, hits, row, dst) = let
  val () = buffer_clear(dst)
  val () = buf_index_var(hmeta)
  val found = hit_copy_file(hmeta, hits, row, dst)
  val () = buf_unindex_var(hmeta)
in found end

implement hit_text(hits, off, n, f, r, x, y, c) =
  if ile(n, 0) then 0
  else let
    val cap = buf_cap(hits)
  in
    font_draw_at(f, r, x, y, hits, off, n, c)
  end
