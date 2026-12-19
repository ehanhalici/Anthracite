fun span_covered{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> int = let
    prval () = doc_bounds(d)
in
    span_covered_from(d, 0, doc_text_len(d))
end

fun mid_bytes{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> int =
    (
        if ieq(doc_text_len(d), 5)
            andalso ieq(eqb(d, 0, 97), 1)
            andalso ieq(eqb(d, 1, 98), 1)
            andalso ieq(eqb(d, 2, 99), 1)
            andalso ieq(eqb(d, 3, 101), 1)
            andalso ieq(eqb(d, 4, 102), 1)
            andalso ieq(doc_caret(d), 3)
        then
            1
        else
            0
    )

fun selftest_delete_mid():<1> int = let
    var d: Doc = doc_open()
    val () = put_str(d, "abcdef")
    val () = doc_caret_step(d, move_by(StepLeft))
    val () = doc_caret_step(d, move_by(StepLeft))
    val () = doc_caret_step(d, move_by(StepLeft))
    val () = doc_delete(d)
    val ok = (
        if ieq(mid_bytes(d), 1) andalso ieq(span_covered(d), 1) then
            1
        else
            0
    )
    val () = doc_free(d)
in
    ok
end

fun tail_bytes{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> int =
    (
        if ieq(doc_text_len(d), 5)
            andalso ieq(eqb(d, 0, 97), 1)
            andalso ieq(eqb(d, 1, 98), 1)
            andalso ieq(eqb(d, 2, 99), 1)
            andalso ieq(eqb(d, 3, 100), 1)
            andalso ieq(eqb(d, 4, 101), 1)
            andalso ieq(doc_caret(d), 5)
        then
            1
        else
            0
    )

fun selftest_delete_tail():<1> int = let
    var d: Doc = doc_open()
    val () = put_str(d, "abcdef")
    val () = doc_caret_step(d, move_by(StepLeft))
    val () = doc_delete(d)
    val ok = (
        if ieq(tail_bytes(d), 1) andalso ieq(span_covered(d), 1) then
            1
        else
            0
    )
    val () = doc_free(d)
in
    ok
end

fun utf_bytes{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> int =
    (
        if ieq(doc_text_len(d), 4)
            andalso ieq(eqb(d, 0, 97), 1)
            andalso ieq(eqb(d, 1, 98), 1)
            andalso ieq(eqb(d, 2, 100), 1)
            andalso ieq(eqb(d, 3, 101), 1)
            andalso ieq(doc_caret(d), 2)
        then
            1
        else
            0
    )

fun selftest_delete_utf():<1> int = let
    var d: Doc = doc_open()
    val () = put_str(d, "abğde")
    val () = doc_set_caret_move(d, 2)
    val () = doc_delete(d)
    val ok = (
        if ieq(utf_bytes(d), 1) andalso ieq(span_covered(d), 1) then
            1
        else
            0
    )
    val () = doc_free(d)
in
    ok
end

fun twice_bytes{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> int =
    (
        if ieq(doc_text_len(d), 4)
            andalso ieq(eqb(d, 0, 97), 1)
            andalso ieq(eqb(d, 1, 98), 1)
            andalso ieq(eqb(d, 2, 99), 1)
            andalso ieq(eqb(d, 3, 102), 1)
            andalso ieq(doc_caret(d), 3)
        then
            1
        else
            0
    )

fun selftest_delete_twice():<1> int = let
    var d: Doc = doc_open()
    val () = put_str(d, "abcdef")
    val () = doc_set_caret_move(d, 3)
    val () = doc_delete(d)
    val () = doc_delete(d)
    val ok = (
        if ieq(twice_bytes(d), 1) andalso ieq(span_covered(d), 1) then
            1
        else
            0
    )
    val () = doc_free(d)
in
    ok
end

fun selftest_delete_part():<1> int = let
    val mid = selftest_delete_mid()
    val tail = selftest_delete_tail()
    val utf = selftest_delete_utf()
    val twice = selftest_delete_twice()
    val () = println!("del_mid=", mid, " del_tail=", tail, " del_utf=", utf, " del_twice=", twice)
in
    (
        if ieq(mid, 1) andalso ieq(tail, 1) andalso ieq(utf, 1) andalso ieq(twice, 1) then
            1
        else
            0
    )
end

fun find_kind_node_left{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    k: NodeKind,
    i: int(i),
    nn: int(n)
):<1> [r:int | r >= ~1; r < n] int(r) =
    if i >= nn then
        ~1
    else if is_kind(doc_node_kind_at(d, i), k) then
        i
    else
        find_kind_node_left(d, k, i + 1, nn)

fun find_kind_node{n,t:nat}(
    d: !DocOf(n, t),
    k: NodeKind,
    i0: int
):<1> [r:int | r >= ~1; r < n; r < DOC_NODE_MAX] int(r) = let
    prval () = doc_bounds(d)
    val nn = doc_node_count(d)
    val [i:int] i = airlock_int(i0)
in
    if i < 0 then
        ~1
    else if i <= nn then
        find_kind_node_left(d, k, i, nn)
    else
        ~1
end

(* The first node of kind k after node prev, or ~1 when there is none or no prev (~1). *)
fun find_kind_node_after{n,t:nat}{p:int | p >= ~1; p < DOC_NODE_MAX}(
    d: !DocOf(n, t),
    k: NodeKind,
    prev: int(p)
):<1> [r:int | r >= ~1; r < n; r < DOC_NODE_MAX] int(r) =
    if prev >= 0 then
        find_kind_node(d, k, arith_add(prev, 1))
    else
        ~1

fun find_heading_by_hashes_left{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    hcount: int,
    i: int(i),
    nn: int(n)
):<1> [r:int | r >= ~1; r < n] int(r) =
    if i >= nn then
        ~1
    else if is_heading(doc_node_kind_at(d, i)) andalso ieq(doc_node_aux_at(d, i), hcount) then
        i
    else
        find_heading_by_hashes_left(d, hcount, i + 1, nn)

fun find_heading_by_hashes{n,t:nat}(
    d: !DocOf(n, t),
    hcount: int,
    i0: int
):<1> [r:int | r >= ~1; r < n; r < DOC_NODE_MAX] int(r) = let
    prval () = doc_bounds(d)
    val nn = doc_node_count(d)
    val [i:int] i = airlock_int(i0)
in
    if i < 0 then
        ~1
    else if i <= nn then
        find_heading_by_hashes_left(d, hcount, i, nn)
    else
        ~1
end

(* Is node i in the table and in fold state want? A node outside the table is in no state. *)
fun node_collapsed_is{n,t:nat}(d: !DocOf(n, t), i: int, want: Toggle):<1> bool =
    case+ node_ix(doc_node_count(d), i) of
    | @{found = true, at = k} => ieq(toggle_int(doc_node_collapsed_at(d, k)), toggle_int(want))
    | @{found = false, at = _} => false

fun node_start_of{n,t:nat}(d: !DocOf(n, t), i: int):<1> Option_vt(Sz) =
    case+ node_ix(doc_node_count(d), i) of
    | @{found = true, at = k} => Some_vt(doc_node_start_at(d, k))
    | @{found = false, at = _} => None_vt()

fun selftest_check_head_preserve():<1> int = let
    var d: Doc = doc_open()
    val () = put_str(d, "# H1\nText 1\n## H2\nText 2\n### H3\nText 3\n# Next\nEnd\n")
    (* Stamps the fold state the check reads; the height is unused. *)
    val _ = doc_layout(d, 18)
    val h2 = find_heading_by_hashes(d, 2, 0)
    val () = doc_toggle(d, h2)
    (* Stamps the fold state the check reads; the height is unused. *)
    val _ = doc_layout(d, 18)
    val h2_c1 = node_collapsed_is(d, h2, On)
    val h1 = find_heading_by_hashes(d, 1, 0)
    val () = doc_toggle(d, h1)
    (* Stamps the fold state the check reads; the height is unused. *)
    val _ = doc_layout(d, 18)
    val h2_c2 = node_collapsed_is(d, h2, On)
    val () = doc_toggle(d, h1)
    (* Stamps the fold state the check reads; the height is unused. *)
    val _ = doc_layout(d, 18)
    val h2_c3 = node_collapsed_is(d, h2, On)
    val ok = h2_c1 andalso h2_c2 andalso h2_c3
    val () = doc_free(d)
in
    if ok then 1 else 0
end

fun selftest_check_list_leaf():<1> int = let
    var d: Doc = doc_open()
    val () = put_str(d, "- Parent\n  - Child\n- Sibling Leaf\n")
    (* Stamps the fold state the check reads; the height is unused. *)
    val _ = doc_layout(d, 18)
    val p_i = find_kind_node(d, KLi, 0)
    val c_i = find_kind_node_after(d, KLi, p_i)
    val s_i = find_kind_node_after(d, KLi, c_i)
    val p_fold = (
        if ige(p_i, 0) then
            doc_is_foldable(d, p_i)
        else
            false
    )
    val c_fold = (
        if ige(c_i, 0) then
            doc_is_foldable(d, c_i)
        else
            false
    )
    val s_fold = (
        if ige(s_i, 0) then
            doc_is_foldable(d, s_i)
        else
            false
    )
    val ok = (
        if p_fold then
            (if c_fold then 0 else if s_fold then 0 else 1)
        else
            0
    ): int
    val () = doc_free(d)
in
    ok
end

fun selftest_check_delimited():<1> int = let
    var d: Doc = doc_open()
    val () = put_str(d, "```rust\nfn main() {}\n```\n")
    (* Stamps the fold state the check reads; the height is unused. *)
    val _ = doc_layout(d, 18)
    val code_i = find_kind_node(d, KCode, 0)
    val fold_ok = (
        if ige(code_i, 0) then
            doc_is_foldable(d, code_i)
        else
            false
    )
    val () =
        if ige(code_i, 0) then
            doc_toggle(d, code_i)
        else
            ()
    (* Stamps the fold state the check reads; the height is unused. *)
    val _ = doc_layout(d, 18)
    val st = (
        case+ node_start_of(d, code_i) of
          ~Some_vt(v) => v
        | ~None_vt() => 0
    ): Sz
    val nn_all = doc_nnodes(d)
    val first_line_hid = doc_layout_line_hidden(d, st, arith_add(st, 5), nn_all)
    val ok = (
        if fold_ok then
            (if ieq(first_line_hid, 0) then 1 else 0)
        else
            0
    ): int
    val () = doc_free(d)
in
    ok
end

fun selftest_check_deep_toggle():<1> int = let
    var d: Doc = doc_open()
    val () = put_str(d, "# H1\nText 1\n## H2\nText 2\n")
    (* Stamps the fold state the check reads; the height is unused. *)
    val _ = doc_layout(d, 18)
    val h1 = find_heading_by_hashes(d, 1, 0)
    val h2 = find_heading_by_hashes(d, 2, 0)
    val () = doc_toggle_deep(d, h1)
    (* Stamps the fold state the check reads; the height is unused. *)
    val _ = doc_layout(d, 18)
    val c1_on = node_collapsed_is(d, h1, On)
    val c2_on = node_collapsed_is(d, h2, On)
    val () = doc_toggle_deep(d, h1)
    (* Stamps the fold state the check reads; the height is unused. *)
    val _ = doc_layout(d, 18)
    val c1_off = node_collapsed_is(d, h1, Off)
    val c2_off = node_collapsed_is(d, h2, Off)
    val ok = (
        if c1_on andalso c2_on andalso c1_off andalso c2_off then
            1
        else
            0
    ): int
    val () = doc_free(d)
in
    ok
end

fun selftest_check_edit_shift():<1> int = let
    var d: Doc = doc_open()
    val () = put_str(d, "# Top\nTop Content\n## Target\nTarget Body\n")
    (* Stamps the fold state the check reads; the height is unused. *)
    val _ = doc_layout(d, 18)
    val h_target = find_heading_by_hashes(d, 2, 0)
    val off_before = (
        case+ node_start_of(d, h_target) of
          ~Some_vt(v) => v
        | ~None_vt() => 0
    ): Sz
    val () =
        if ige(h_target, 0) then
            doc_toggle(d, h_target)
        else
            ()
    val has_before = fold_has(d, off_before)
    val () = folds_apply_edit(d, 0, 0, 10)
    val has_after_shifted = fold_has(d, arith_add(off_before, 10))
    val ok = (
        if not(has_before) then
            0
        else if has_after_shifted then
            1
        else
            0
    ): int
    val () = doc_free(d)
in
    ok
end

fun selftest_folding_model():<1> int = let
    val p_ok = selftest_check_head_preserve()
    val l_ok = selftest_check_list_leaf()
    val d_ok = selftest_check_delimited()
    val dt_ok = selftest_check_deep_toggle()
    val es_ok = selftest_check_edit_shift()
    val () = println!(
        "fold_preserve=",
        p_ok,
        " fold_leaf=",
        l_ok,
        " fold_delim=",
        d_ok,
        " fold_deep=",
        dt_ok,
        " fold_shift=",
        es_ok
    )
in
    if ieq(p_ok, 1)
        andalso ieq(l_ok, 1)
        andalso ieq(d_ok, 1)
        andalso ieq(dt_ok, 1)
        andalso ieq(es_ok, 1)
    then
        1
    else
        0
end
