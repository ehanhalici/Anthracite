#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_errors.sats"
staload "data_text/normalization/normalization_hangul.sats"
staload "data_text/normalization/normalization_row.sats"
staload "data_text/normalization/normalization_data.sats"

#include "data_text/normalization/normalization_table_words.hats"
fun dense_word{c,r,m,p:nat | 4*norm_words(r,m,p) <= c}{s:nat | s < UNICODE_DENSE_SCALARS}(
  b: !BufN(c), r: int(r), m: int(m), p: int(p), s: int(s)): int = bufn_get32(b, 8 + 9*r + m + 3*p + s)

fun table_search_exhausted(): int = anth_die_int()
fun table_index_invalid(): int = anth_die_int()
fun table_row_invalid(cp: int): NormalizationRow = let val () = anth_die_void() in normalization_default_row(cp) end

(* Rows are sorted by scalar: binary search over [low, high). *)
fun row_search{c,r,m,p:nat | 4*norm_words(r,m,p) <= c}{f:nat} .<f>. (
  fuel: int(f), b: !BufN(c), r: int(r), m: int(m), p: int(p), cp: int, low: natLte(r), high: natLte(r)
): int = if low >= high then ~1 else if fuel = 0 then table_search_exhausted() else let
    val mid = airlock_int(low + half(high - low))
  in if mid < 0 then ~1 else if mid >= r then ~1 else let val value = row_field(b,r,m,p,mid,0) in
      if ilt(cp,value) then row_search(fuel-1,b,r,m,p,cp,low,mid)
      else if igt(cp,value) then row_search(fuel-1,b,r,m,p,cp,mid + 1,high) else mid end end
fun row_of{c,r,m,p:nat | 4*norm_words(r,m,p) <= c}(b: !BufN(c), r: int(r), m: int(m), p: int(p), cp: int): int = let
  val s = airlock_int(cp)
in if s >= 0 then (if s < UNICODE_DENSE_SCALARS then dense_word(b,r,m,p,s) else row_search(r + 1,b,r,m,p,cp,0,r))
  else row_search(r + 1,b,r,m,p,cp,0,r) end

(* Pairs are sorted by (left, right). *)
fun pair_search{c,r,m,p:nat | 4*norm_words(r,m,p) <= c}{f:nat} .<f>. (
  fuel: int(f), b: !BufN(c), r: int(r), m: int(m), p: int(p), left: int, right: int, low: natLte(p), high: natLte(p)
): int = if low >= high then ~1 else if fuel = 0 then table_search_exhausted() else let
    val mid = airlock_int(low + half(high - low))
  in if mid < 0 then ~1 else if mid >= p then ~1 else let
      val first = pair_word(b,r,m,p,mid,0) val second = pair_word(b,r,m,p,mid,1)
      val smaller = ilt(left,first) orelse (ieq(left,first) andalso ilt(right,second))
      val larger = igt(left,first) orelse (ieq(left,first) andalso igt(right,second))
    in if smaller then pair_search(fuel-1,b,r,m,p,left,right,low,mid)
      else if larger then pair_search(fuel-1,b,r,m,p,left,right,mid + 1,high)
      else pair_word(b,r,m,p,mid,2) end end

(* ---- load: dense row index after the validated words ---- *)
fun dense_clear{c,r,m,p:nat | 4*norm_words(r,m,p) <= c}{s:nat | s <= UNICODE_DENSE_SCALARS} .<UNICODE_DENSE_SCALARS-s>. (
  b: !BufN(c), r: int(r), m: int(m), p: int(p), s: int(s)): void =
  if s < UNICODE_DENSE_SCALARS then let val () = bufn_set32(b, 8 + 9*r + m + 3*p + s, ~1) in dense_clear(b,r,m,p,s + 1) end
  else ()
(* Rows ascend by scalar, so the dense ones come first. *)
fun dense_rows{c,r,m,p:nat | 4*norm_words(r,m,p) <= c}{i:nat | i <= r} .<r-i>. (
  b: !BufN(c), r: int(r), m: int(m), p: int(p), i: int(i)): void =
  if i >= r then () else let val s = airlock_int(row_field(b,r,m,p,i,0)) in
    if s < 0 then () else if s >= UNICODE_DENSE_SCALARS then ()
    else let val () = bufn_set32(b, 8 + 9*r + m + 3*p + s, i) in dense_rows(b,r,m,p,i + 1) end end
fun grown(b0: Buf, words: int): Buf = let
  var b: Buf = b0 val bytes = imul(words,WORD32_BYTES)
  val () = buf_ensure(b,bytes) val () = buf_set_len(b,bytes)
in b end
fun indexed{c,r,m,p:nat}(b: BufN(c), header: NormalizationHeader, r: int(r), m: int(m), p: int(p)): NormalizationLoad =
  if bufn_capacity(b) >= 4*(8 + 9*r + m + 3*p + UNICODE_DENSE_SCALARS) then let
    val () = dense_clear(b,r,m,p,0) val () = dense_rows(b,r,m,p,0)
  in NormalizationLoaded(NormalizationData(b,header,r,m,p)) end
  else let val () = bufn_free(b) in NormalizationRejected(NormLength()) end
implement normalization_data_open(bytes,header) = let
  val r = airlock_nat(header.rows) val m = airlock_nat(header.mappings) val p = airlock_nat(header.pairs)
  val words = iadd(idiv(buf_len(bytes),WORD32_BYTES),UNICODE_DENSE_SCALARS)
in indexed(buf_index_open(grown(bytes,words)),header,r,m,p) end

(* ---- lookups ---- *)
implement normalization_header(data) = let val+ NormalizationData(_,header,_,_,_) = data in header end

fun dense_match{c,r,m,p:nat | 4*norm_words(r,m,p) <= c}{s:nat | s <= UNICODE_DENSE_SCALARS} .<UNICODE_DENSE_SCALARS-s>. (
  b: !BufN(c), r: int(r), m: int(m), p: int(p), s: int(s)): bool =
  if s < UNICODE_DENSE_SCALARS then
    ieq(dense_word(b,r,m,p,s),row_search(r + 1,b,r,m,p,s,0,r)) andalso dense_match(b,r,m,p,s + 1)
  else true
implement normalization_dense_match(data) = let val+ NormalizationData(b,_,r,m,p) = data in dense_match(b,r,m,p,0) end

implement normalization_info(data,cp) = let
  val+ NormalizationData(b,_,r,m,p) = data
  val row = airlock_int(row_of(b,r,m,p,cp))
in if row < 0 then normalization_leaf_info(cp) else if row < r then row_read(b,r,m,p,row) else table_row_invalid(cp) end

implement normalization_row_at(data,i) = let
  val+ NormalizationData(b,_,r,m,p) = data
  val i = airlock_int(i)
in if i < 0 then table_row_invalid(0) else if i < r then row_read(b,r,m,p,i) else table_row_invalid(0) end

implement normalization_mapping(data,index) = let
  val+ NormalizationData(b,_,r,m,p) = data
  val k = airlock_int(index)
in if k < 0 then table_index_invalid() else if k < m then mapping_word(b,r,m,p,k) else table_index_invalid() end

implement normalization_pair_field(data,i,field) = let
  val+ NormalizationData(b,_,r,m,p) = data
  val k = airlock_int(i) val f = airlock_int(field)
in if k < 0 then table_index_invalid() else if k >= p then table_index_invalid()
  else if f < 0 then table_index_invalid() else if f >= 3 then table_index_invalid()
  else pair_word(b,r,m,p,k,f) end

implement normalization_compose_pair(data,left,right) = let
  val hangul = normalization_hangul_compose(left,right)
in if ige(hangul,0) then hangul else let
    val+ NormalizationData(b,_,r,m,p) = data
  in pair_search(p + 1,b,r,m,p,left,right,0,p) end end

implement normalization_dispose(data) = let val+ ~NormalizationData(b,_,_,_,_) = data in bufn_free(b) end
