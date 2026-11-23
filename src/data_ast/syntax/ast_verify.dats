#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "airlock.sats"
staload "os/fs.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast_verify.sats"

(* The checks below walk nodes i..n-1 (left = n - i remaining, one per step). *)
fun v_i1_left{nD1,tD1:nat} {k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), i: int): bool =
  if left = 0 then true
  else let
    val st = doc_node_start(d, i)
    val prev_ok = if i > 0 then st >= doc_node_start(d, isub(i, 1)) else true
    val p = doc_node_parent(d, i)
    val p_ok = if p >= 0 then p < i else true
  in
    if prev_ok andalso p_ok then v_i1_left(left - 1, d, iadd(i, 1))
    else false
  end

fun verify_i1{nD1,tD1:nat}(d: !DocOf(nD1, tD1), n: int): bool = v_i1_left(airlock_nat(imax(0, n)), d, 0)

fun v_i2_node{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, n: int): bool = let
  val p = doc_node_parent(d, i)
  val sub = doc_node_subend(d, i)
  val fc = doc_node_first_child(d, i)
  val sib = doc_node_next_sib(d, i)
  val p_ok = p < i andalso p >= ~1
  val sub_ok = sub > i andalso sub <= n
  val fc_ok = if sub = iadd(i, 1) then fc = ~1 else fc = iadd(i, 1)
  val sib_ok = if sib >= 0 then sib = sub andalso doc_node_parent(d, sib) = p else true
in
  p_ok andalso sub_ok andalso fc_ok andalso sib_ok
end

fun v_i2_left{nD1,tD1:nat} {k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), i: int, n: int): bool =
  if left = 0 then true
  else if v_i2_node(d, i, n) then v_i2_left(left - 1, d, iadd(i, 1), n)
  else false

fun verify_i2{nD1,tD1:nat}(d: !DocOf(nD1, tD1), n: int): bool = v_i2_left(airlock_nat(imax(0, n)), d, 0, n)

(* A sibling chain visits distinct nodes, so it has at most n links; a longer
   chain is a cycle and violates the invariant. *)
fun v_i3_child_left{nD1,tD1:nat} {k:nat} .<k>. (
  left: int(k), d: !DocOf(nD1, tD1), c: int, st: int, en: int, n: int
): bool =
  if c < 0 orelse c >= n then true
  else if left = 0 then false
  else let
    val c_st = doc_node_start(d, c)
    val c_en = doc_node_end(d, c)
    val in_bounds = c_st >= st andalso c_en <= en
    val next_c = doc_node_next_sib(d, c)
    val ord_ok = if next_c >= 0 andalso next_c < n then c_en <= doc_node_start(d, next_c) else true
  in
    if in_bounds andalso ord_ok then v_i3_child_left(left - 1, d, next_c, st, en, n)
    else false
  end

fun v_i3_left{nD1,tD1:nat} {k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), i: int, n: int): bool =
  if left = 0 then true
  else let
    val fc = doc_node_first_child(d, i)
    val st = doc_node_start(d, i)
    val en = doc_node_end(d, i)
    val c_ok = if fc >= 0 then v_i3_child_left(airlock_nat(imax(0, n)), d, fc, st, en, n) else true
  in
    if c_ok then v_i3_left(left - 1, d, iadd(i, 1), n)
    else false
  end

fun verify_i3{nD1,tD1:nat}(d: !DocOf(nD1, tD1), n: int): bool = v_i3_left(airlock_nat(imax(0, n)), d, 0, n)

fun v_i4_left{nD1,tD1:nat} {k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), i: int, len: int): bool =
  if left = 0 then true
  else let
    val st = doc_node_start(d, i)
    val en = doc_node_end(d, i)
  in
    if st >= 0 andalso st < en andalso en <= len then v_i4_left(left - 1, d, iadd(i, 1), len)
    else false
  end

fun verify_i4{nD1,tD1:nat}(d: !DocOf(nD1, tD1), n: int, len: int): bool = v_i4_left(airlock_nat(imax(0, n)), d, 0, len)

fun is_gutter_byte(b: int): bool =
  b = 32 orelse b = 9 orelse b = 10 orelse b = 13 orelse b = 62

fun v_gap_left{nD1,tD1:nat} {k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), p: int): bool =
  if left = 0 then true
  else if is_gutter_byte(doc_byte(d, p)) then v_gap_left(left - 1, d, iadd(p, 1))
  else false

fun v_gap{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, end_p: int): bool =
  v_gap_left(airlock_nat(imax(0, isub(end_p, p))), d, p)

fun v_i5_left{nD1,tD1:nat} {k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), i: int, n: int): bool =
  if left = 0 then true
  else let
    val sib = doc_node_next_sib(d, i)
    val gap_ok =
      if sib >= 0 andalso sib < n then
        v_gap(d, doc_node_end(d, i), doc_node_start(d, sib))
      else true
  in
    if gap_ok then v_i5_left(left - 1, d, iadd(i, 1), n)
    else false
  end

fun verify_i5{nD1,tD1:nat}(d: !DocOf(nD1, tD1), n: int): bool = v_i5_left(airlock_nat(imax(0, n)), d, 0, n)

fun v_i6_left{nD1,tD1:nat} {k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), i: int): bool =
  if left = 0 then true
  else let
    val dp = doc_node_depth(d, i)
    val p = doc_node_parent(d, i)
    val dp_ok = if p < 0 then dp = 0 else dp = iadd(doc_node_depth(d, p), 1)
  in
    if dp_ok then v_i6_left(left - 1, d, iadd(i, 1))
    else false
  end

fun verify_i6{nD1,tD1:nat}(d: !DocOf(nD1, tD1), n: int): bool = v_i6_left(airlock_nat(imax(0, n)), d, 0)

fun v_i7_left{nD1,tD1:nat} {k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), i: int, max_dp: int): bool =
  if left = 0 then true
  else if doc_node_depth(d, i) <= max_dp then v_i7_left(left - 1, d, iadd(i, 1), max_dp)
  else false

fun verify_i7{nD1,tD1:nat}(d: !DocOf(nD1, tD1), n: int): bool =
  if n > MAX_NODES then false
  else v_i7_left(airlock_nat(imax(0, n)), d, 0, MAX_BLOCK_DEPTH + MAX_INLINE_DEPTH + 2)

(* KH1..KH6 have kind codes 2..7 (doc.sats kind_code, total over NodeKind). *)
fun h_level(k: NodeKind): int = let val code = kind_code(k) in
  if code >= 2 andalso code <= 7 then code - 1 else 0 end

fun v_i8_check{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int): bool = let
  val k = doc_node_kind(d, i)
  val aux = doc_node_aux(d, i)
in
  if is_heading(k) then aux = h_level(k)
  else if is_kind(k, KCode) then aux >= 0
  else true
end

fun v_i8_left{nD1,tD1:nat} {k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), i: int): bool =
  if left = 0 then true
  else if v_i8_check(d, i) then v_i8_left(left - 1, d, iadd(i, 1))
  else false

fun verify_i8{nD1,tD1:nat}(d: !DocOf(nD1, tD1), n: int): bool = v_i8_left(airlock_nat(imax(0, n)), d, 0)

implement ast_verify(d) = let
  val n = doc_nnodes(d)
  val len = doc_len(d)
in
  if n = 0 then 0
  else if not(verify_i1(d, n)) then 1
  else if not(verify_i2(d, n)) then 2
  else if not(verify_i3(d, n)) then 3
  else if not(verify_i4(d, n, len)) then 4
  else if not(verify_i5(d, n)) then 5
  else if not(verify_i6(d, n)) then 6
  else if not(verify_i7(d, n)) then 7
  else if not(verify_i8(d, n)) then 8
  else 0
end
