#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/normalization/normalization_row.sats"
staload "data_text/normalization/normalization_pairs.sats"
staload "data_text/normalization/normalization_writer.sats"

fun limits {n:nat} .<n>. (n: int(n), draft: !NormalizationDraft, i: int, max_depth: int, max_expansion: int): @(int,int) =
  if n = 0 then @(max_depth,max_expansion) else let
    val row = normalization_draft_row(draft,i)
  in limits(n-1,draft,iadd(i,1),imax(max_depth,row.depth),imax(max_expansion,row.compatibility)) end

(* The output holds the header (8 words), n rows, m mapping words and p pairs
   (3 words each): its capacity c covers norm_body(n,m,p) words, fixed when it
   is allocated, so every write below is proven. *)
fun header{c,n,m,p:nat | 4*norm_body(n,m,p) <= c}(
  output: !BufN(c), draft: !NormalizationDraft, count: int(n), mappings: int(m), pairs: int(p)
): void = let
  val @(depth,expansion) = limits(count,draft,0,1,3)
  val () = bufn_set32(output,0,NORMALIZATION_MAGIC)
  val () = bufn_set32(output,1,NORMALIZATION_VERSION)
  val () = bufn_set32(output,2,count)
  val () = bufn_set32(output,3,mappings)
  val () = bufn_set32(output,4,pairs)
  val () = bufn_set32(output,5,expansion)
  val () = bufn_set32(output,6,depth)
in bufn_set32(output,7,0) end

fun rows{c,n,m,p,i:nat | 4*norm_body(n,m,p) <= c; i <= n} .<n-i>. (
  n: int(n), m: int(m), p: int(p), draft: !NormalizationDraft, output: !BufN(c), i: int(i)
): void = if i >= n then () else let
  val () = normalization_row_write(output,8+9*i,normalization_draft_row(draft,i))
in rows(n,m,p,draft,output,i+1) end

fun mappings{c,n,m,p,i:nat | 4*norm_body(n,m,p) <= c; i <= m} .<m-i>. (
  n: int(n), m: int(m), p: int(p), draft: !NormalizationDraft, output: !BufN(c), i: int(i)
): void = if i >= m then () else let
  val () = bufn_set32(output,8+9*n+i,normalization_draft_mapping(draft,i))
in mappings(n,m,p,draft,output,i+1) end

fun copy_pairs{c,pc,n,m,p,i:nat | 4*norm_body(n,m,p) <= c; 12*p <= pc; i <= 3*p} .<3*p-i>. (
  n: int(n), m: int(m), p: int(p), pairs: !BufN(pc), output: !BufN(c), i: int(i)
): void = if i >= 3*p then () else let
  val () = bufn_set32(output,8+9*n+m+i,bufn_get32(pairs,i))
in copy_pairs(n,m,p,pairs,output,i+1) end

fun fill{c,pc,n,m,p:nat | 4*norm_body(n,m,p) <= c; 12*p <= pc}(
  n: int(n), m: int(m), p: int(p), draft: !NormalizationDraft, pairs: !BufN(pc), output: !BufN(c)
): void = let
  val () = header(output,draft,n,m,p)
  val () = rows(n,m,p,draft,output,0)
  val () = mappings(n,m,p,draft,output,0)
in copy_pairs(n,m,p,pairs,output,0) end

fun write_out{pc,n,m,p:nat | 12*p <= pc}(
  n: int(n), m: int(m), p: int(p), draft: !NormalizationDraft, pairs: !BufN(pc), path: string
): bool = let
  val output = bufn_make(4*(8+9*n+m+3*p))
  val () = fill(n,m,p,draft,pairs,output)
  val size = 4*(8+9*n+m+3*p)
  val () = bufn_set_len(output,size)
  val bytes = buf_index_close(output)
  val written = fs_write_buf(path,bytes,size)
  val () = buf_free(bytes)
in ieq(written,1) end

(* invariant: pair index capacity equals 12 bytes per pair, allocated just above *)
fun pairs_invalid(pairs: Buf): bool = let val () = buf_free(pairs) in anth_die_bool() end

implement normalization_draft_write(draft,path) = let
  val n = airlock_nat(normalization_draft_count(draft))
  val m = airlock_nat(normalization_draft_mappings(draft))
  val pairs = normalization_draft_pairs(draft)
  val p = airlock_nat(idiv(buf_len(pairs),12))
  val indexed = buf_index_open(pairs)
in if bufn_capacity(indexed) >= 12*p then let
    val ok = write_out(n,m,p,draft,indexed,path)
    val () = bufn_free(indexed)
  in ok end else pairs_invalid(buf_index_close(indexed)) end
