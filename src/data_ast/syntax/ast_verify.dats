#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast_verify.sats"

(* The checks below walk the nodes i = 0..n-1 (n the static node count); a
   node link read from a field is parsed with node_ix before it is followed, a
   link outside the table is a violation of the invariant (false). *)
fun v_i1{n,t:nat}{i:nat | i <= n} .<n-i>. (d: !DocOf(n, t), n: int(n), i: int(i)):<1> bool = let
    prval () = doc_bounds(d)
in
    if i >= n then
        true
    else let
        val st = doc_node_start_at(d, i)
        val prev_ok =
            if i > 0 then
                st >= doc_node_start_at(d, i - 1)
            else
                true
        val p = doc_node_parent_at(d, i)
        val p_ok = if p >= 0 then p < i else true
    in
        if prev_ok andalso p_ok then
            v_i1(d, n, i + 1)
        else
            false
    end
end

fn verify_i1{n,t:nat}(d: !DocOf(n, t), n: int(n)):<1> bool = v_i1(d, n, 0)

fn v_i2_node{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), n: int(n), i: int(i)):<1> bool = let
    prval () = doc_bounds(d)
    val p = doc_node_parent_at(d, i)
    val sub = doc_node_subend_at(d, i)
    val fc = doc_node_first_child_at(d, i)
    val sib = doc_node_next_sib_at(d, i)
    val p_ok = p < i andalso p >= ~1
    val sub_ok = sub > i andalso sub <= n
    val fc_ok = if sub = i + 1 then fc = ~1 else fc = i + 1
    val sib_ok =
        if sib >= 0 then (
            case+ node_ix(n, sib) of
            | @{found = false, at = _} => false
            | @{found = true, at = s} => sib = sub andalso doc_node_parent_at(d, s) = p
        ) else
            true
in
    p_ok andalso sub_ok andalso fc_ok andalso sib_ok
end

fun v_i2{n,t:nat}{i:nat | i <= n} .<n-i>. (d: !DocOf(n, t), n: int(n), i: int(i)):<1> bool = let
    prval () = doc_bounds(d)
in
    if i >= n then
        true
    else if v_i2_node(d, n, i) then
        v_i2(d, n, i + 1)
    else
        false
end

fn verify_i2{n,t:nat}(d: !DocOf(n, t), n: int(n)):<1> bool = v_i2(d, n, 0)

(* A sibling chain visits distinct nodes, so it has at most n links; a longer
   chain is a cycle and violates the invariant. *)
fun v_i3_child_left{n,t:nat}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    n: int(n),
    c: int,
    st: int,
    en: int
):<1> bool =
    case+ node_ix(n, c) of
    | @{found = false, at = _} => true
    | @{found = true, at = ci} =>
        if left = 0 then
            false
        else let
            val c_st = doc_node_start_at(d, ci)
            val c_en = doc_node_end_at(d, ci)
            val in_bounds = c_st >= st andalso c_en <= en
            val next_c = doc_node_next_sib_at(d, ci)
            val ord_ok = (
                case+ node_ix(n, next_c) of
                | @{found = false, at = _} => true
                | @{found = true, at = nx} => c_en <= doc_node_start_at(d, nx)
            )
        in
            if in_bounds andalso ord_ok then
                v_i3_child_left(left - 1, d, n, next_c, st, en)
            else
                false
        end

fun v_i3{n,t:nat}{i:nat | i <= n} .<n-i>. (d: !DocOf(n, t), n: int(n), i: int(i)):<1> bool = let
    prval () = doc_bounds(d)
in
    if i >= n then
        true
    else let
        val fc = doc_node_first_child_at(d, i)
        val st = doc_node_start_at(d, i)
        val en = doc_node_end_at(d, i)
        val c_ok =
            if fc >= 0 then
                v_i3_child_left(n, d, n, fc, st, en)
            else
                true
    in
        if c_ok then v_i3(d, n, i + 1) else false
    end
end

fn verify_i3{n,t:nat}(d: !DocOf(n, t), n: int(n)):<1> bool = v_i3(d, n, 0)

fun v_i4{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    len: int
):<!ntm> bool = let
    prval () = doc_bounds(d)
in
    if i >= n then
        true
    else let
        val st = doc_node_start_at(d, i)
        val en = doc_node_end_at(d, i)
    in
        if st >= 0 andalso st < en andalso en <= len then
            v_i4(d, n, i + 1, len)
        else
            false
    end
end

fn verify_i4{n,t:nat}(d: !DocOf(n, t), n: int(n), len: int):<!ntm> bool = v_i4(d, n, 0, len)

fn is_gutter_byte(b: int):<> bool = b = 32 orelse b = 9 orelse b = 10 orelse b = 13 orelse b = 62

(* The bytes [p, e) with e <= t are all gutter bytes. *)
fun v_gap_scan{n,t:nat}{p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<!ntm> bool = let
    prval () = doc_bounds(d)
in
    if p >= e then
        true
    else if is_gutter_byte(doc_byte_at(d, p)) then
        v_gap_scan(d, p + 1, e)
    else
        false
end

(* The gap [p0, e0): empty when e0 <= p0, a violation when it leaves the text. Each end is
   parsed against the text once (text_ix over t + 1 positions: 0..t); an end the parse
   refuses is a negative or a past-the-end value, which the plain comparisons below
   place. *)
fn v_gap{n,t:nat}(d: !DocOf(n, t), p0: int, e0: int):<!ntm> bool = let
    prval () = doc_bounds(d)
    val t = doc_text_len(d)
in
    case+ text_ix(t + 1, p0) of
    | @{found = false, at = _} =>
        (* p0 < 0 is a violation; p0 > t: empty, or an end past the text *)
        if p0 < 0 then false else e0 <= p0
    | @{found = true, at = p} =>
        case+ text_ix(t + 1, e0) of
        | @{found = false, at = _} => e0 <= p
        | @{found = true, at = e} => if e <= p then true else v_gap_scan(d, p, e)
end

fun v_i5{n,t:nat}{i:nat | i <= n} .<n-i>. (d: !DocOf(n, t), n: int(n), i: int(i)):<1> bool = let
    prval () = doc_bounds(d)
in
    if i >= n then
        true
    else let
        val sib = doc_node_next_sib_at(d, i)
        val gap_ok = (
            case+ node_ix(n, sib) of
            | @{found = false, at = _} => true
            | @{found = true, at = s} => v_gap(d, doc_node_end_at(d, i), doc_node_start_at(d, s))
        )
    in
        if gap_ok then v_i5(d, n, i + 1) else false
    end
end

fn verify_i5{n,t:nat}(d: !DocOf(n, t), n: int(n)):<1> bool = v_i5(d, n, 0)

fun v_i6{n,t:nat}{i:nat | i <= n} .<n-i>. (d: !DocOf(n, t), n: int(n), i: int(i)):<1> bool = let
    prval () = doc_bounds(d)
in
    if i >= n then
        true
    else let
        val dp = doc_node_depth_at(d, i)
        val p = doc_node_parent_at(d, i)
        val dp_ok =
            if p < 0 then
                dp = 0
            else
                case+ node_ix(n, p) of
                | @{found = false, at = _} => false
                | @{found = true, at = pi} => dp - 1 = doc_node_depth_at(d, pi)
    in
        if dp_ok then v_i6(d, n, i + 1) else false
    end
end

fn verify_i6{n,t:nat}(d: !DocOf(n, t), n: int(n)):<1> bool = v_i6(d, n, 0)

fun v_i7{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    max_dp: int
):<1> bool = let
    prval () = doc_bounds(d)
in
    if i >= n then
        true
    else if doc_node_depth_at(d, i) <= max_dp then
        v_i7(d, n, i + 1, max_dp)
    else
        false
end

fn verify_i7{n,t:nat}(d: !DocOf(n, t), n: int(n)):<1> bool =
    if n > MAX_NODES then
        false
    else
        v_i7(d, n, 0, MAX_BLOCK_DEPTH + MAX_INLINE_DEPTH + 2)

(* KH1..KH6 have kind codes 2..7 (doc.sats kind_code, total over NodeKind). *)
fn h_level(k: NodeKind):<> int = let
    val code = kind_code(k)
in
    if code >= 2 andalso code <= 7 then
        code - 1
    else
        0
end

fn v_i8_check{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> bool = let
    val k = doc_node_kind_at(d, i)
    val aux = doc_node_aux_at(d, i)
in
    if is_heading(k) then
        aux = h_level(k)
    else if is_kind(k, KCode) then
        aux >= 0
    else
        true
end

fun v_i8{n,t:nat}{i:nat | i <= n} .<n-i>. (d: !DocOf(n, t), n: int(n), i: int(i)):<1> bool = let
    prval () = doc_bounds(d)
in
    if i >= n then
        true
    else if v_i8_check(d, i) then
        v_i8(d, n, i + 1)
    else
        false
end

fn verify_i8{n,t:nat}(d: !DocOf(n, t), n: int(n)):<1> bool = v_i8(d, n, 0)

implement ast_verify(d) = let
    val n = doc_node_count(d)
    val len = doc_text_len(d)
in
    if n = 0 then
        0
    else if not(verify_i1(d, n)) then
        1
    else if not(verify_i2(d, n)) then
        2
    else if not(verify_i3(d, n)) then
        3
    else if not(verify_i4(d, n, len)) then
        4
    else if not(verify_i5(d, n)) then
        5
    else if not(verify_i6(d, n)) then
        6
    else if not(verify_i7(d, n)) then
        7
    else if not(verify_i8(d, n)) then
        8
    else
        0
end
