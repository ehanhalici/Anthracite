fun span_covered{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> bool = let
    prval () = doc_bounds(d)
    val tl = doc_text_len(d)
in
    span_covered_from(d, 0, tl)
end

fun mid_bytes{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> bool =
    ieq(doc_text_len(d), 5)
        andalso byte_at_is(d, 0, 97)
        andalso byte_at_is(d, 1, 98)
        andalso byte_at_is(d, 2, 99)
        andalso byte_at_is(d, 3, 101)
        andalso byte_at_is(d, 4, 102)
        andalso ieq(doc_caret(d), 3)

fun selftest_delete_mid():<1> CheckPassed = let
    var d: Doc = doc_open()
    val () = put_str(d, "abcdef")
    val () = doc_caret_step(d, move_by(StepLeft))
    val () = doc_caret_step(d, move_by(StepLeft))
    val () = doc_caret_step(d, move_by(StepLeft))
    val () = doc_delete(d)
    val ok = (
        if mid_bytes(d) andalso span_covered(d) then
            1
        else
            0
    )
    val () = doc_free(d)
in
    ok
end

fun tail_bytes{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> bool =
    ieq(doc_text_len(d), 5)
        andalso byte_at_is(d, 0, 97)
        andalso byte_at_is(d, 1, 98)
        andalso byte_at_is(d, 2, 99)
        andalso byte_at_is(d, 3, 100)
        andalso byte_at_is(d, 4, 101)
        andalso ieq(doc_caret(d), 5)

fun selftest_delete_tail():<1> CheckPassed = let
    var d: Doc = doc_open()
    val () = put_str(d, "abcdef")
    val () = doc_caret_step(d, move_by(StepLeft))
    val () = doc_delete(d)
    val ok = (
        if tail_bytes(d) andalso span_covered(d) then
            1
        else
            0
    )
    val () = doc_free(d)
in
    ok
end

fun utf_bytes{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> bool =
    ieq(doc_text_len(d), 4)
        andalso byte_at_is(d, 0, 97)
        andalso byte_at_is(d, 1, 98)
        andalso byte_at_is(d, 2, 100)
        andalso byte_at_is(d, 3, 101)
        andalso ieq(doc_caret(d), 2)

fun selftest_delete_utf():<1> CheckPassed = let
    var d: Doc = doc_open()
    val () = put_str(d, "abğde")
    val () = doc_set_caret_move(d, 2)
    val () = doc_delete(d)
    val ok = (
        if utf_bytes(d) andalso span_covered(d) then
            1
        else
            0
    )
    val () = doc_free(d)
in
    ok
end

fun twice_bytes{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> bool =
    ieq(doc_text_len(d), 4)
        andalso byte_at_is(d, 0, 97)
        andalso byte_at_is(d, 1, 98)
        andalso byte_at_is(d, 2, 99)
        andalso byte_at_is(d, 3, 102)
        andalso ieq(doc_caret(d), 3)

fun selftest_delete_twice():<1> CheckPassed = let
    var d: Doc = doc_open()
    val () = put_str(d, "abcdef")
    val () = doc_set_caret_move(d, 3)
    val () = doc_delete(d)
    val () = doc_delete(d)
    val ok = (
        if twice_bytes(d) andalso span_covered(d) then
            1
        else
            0
    )
    val () = doc_free(d)
in
    ok
end

fun selftest_delete_part():<1> DocSelftestDelete =
    @{
        mid = selftest_delete_mid(),
        tail = selftest_delete_tail(),
        utf = selftest_delete_utf(),
        twice = selftest_delete_twice()
    }

fn delete_passed(r: DocSelftestDelete):<1> bool =
    ieq(r.mid, 1) andalso ieq(r.tail, 1) andalso ieq(r.utf, 1) andalso ieq(r.twice, 1)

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

fun find_kind_node{n,t:nat}{i:nat}(
    d: !DocOf(n, t),
    k: NodeKind,
    i: int(i)
):<1> [r:int | r >= ~1; r < n; r < DOC_NODE_MAX] int(r) = let
    prval () = doc_bounds(d)
    val nn = doc_node_count(d)
in
    if i <= nn then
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
    level: NodeAux,
    i: int(i),
    nn: int(n)
):<1> [r:int | r >= ~1; r < n] int(r) =
    if i >= nn then
        ~1
    else if is_heading(doc_node_kind_at(d, i)) andalso doc_node_aux_at(d, i) = level then
        i
    else
        find_heading_by_hashes_left(d, level, i + 1, nn)

fun find_heading_by_hashes{n,t:nat}{i:nat}(
    d: !DocOf(n, t),
    level: NodeAux,
    i: int(i)
):<1> [r:int | r >= ~1; r < n; r < DOC_NODE_MAX] int(r) = let
    prval () = doc_bounds(d)
    val nn = doc_node_count(d)
in
    if i <= nn then
        find_heading_by_hashes_left(d, level, i, nn)
    else
        ~1
end

(* Is node i in the table and in fold state want? A node outside the table is in no state. *)
fun node_collapsed_is{n,t:nat}(d: !DocOf(n, t), i: NodeRef, want: Toggle):<1> bool =
    case+ node_ix(doc_node_count(d), i) of
    | @{found = true, at = k} => toggle_int(doc_node_collapsed_at(d, k)) = toggle_int(want)
    | @{found = false, at = _} => false

fun node_start_of{n,t:nat}(d: !DocOf(n, t), i: NodeRef):<1> Option_vt(DocPos) =
    case+ node_ix(doc_node_count(d), i) of
    | @{found = true, at = k} => Some_vt(doc_node_start_at(d, k))
    | @{found = false, at = _} => None_vt()

fun selftest_check_head_preserve():<1> CheckPassed = let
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

fun selftest_check_list_leaf():<1> CheckPassed = let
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
    ): CheckPassed
    val () = doc_free(d)
in
    ok
end

fun selftest_check_delimited():<1> CheckPassed = let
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
    ): DocPos
    val first_line = doc_line_of(d, st)
    val first_line_hid = doc_is_line_hidden(d, first_line)
    val ok = (
        if fold_ok then
            (if ieq(first_line_hid, 0) then 1 else 0)
        else
            0
    ): CheckPassed
    val () = doc_free(d)
in
    ok
end

fun selftest_check_deep_toggle():<1> CheckPassed = let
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
    ): CheckPassed
    val () = doc_free(d)
in
    ok
end

fun selftest_check_edit_shift():<1> CheckPassed = let
    var d: Doc = doc_open()
    val () = put_str(d, "# Top\nTop Content\n## Target\nTarget Body\n")
    (* Stamps the fold state the check reads; the height is unused. *)
    val _ = doc_layout(d, 18)
    val h_target = find_heading_by_hashes(d, 2, 0)
    val () =
        if ige(h_target, 0) then
            doc_toggle(d, h_target)
        else
            ()
    (* The target's line starts at byte 18, and at 28 after ten bytes before it. *)
    val has_before = fold_has(d, 18)
    val () = folds_apply_edit(d, 0, 0, 10)
    val has_after_shifted = fold_has(d, 28)
    val ok = (
        if not(has_before) then
            0
        else if has_after_shifted then
            1
        else
            0
    ): CheckPassed
    val () = doc_free(d)
in
    ok
end

fun selftest_folding_model():<1> DocSelftestFolding =
    @{
        preserve = selftest_check_head_preserve(),
        leaf = selftest_check_list_leaf(),
        delim = selftest_check_delimited(),
        deep = selftest_check_deep_toggle(),
        shift = selftest_check_edit_shift()
    }

fn folding_passed(f: DocSelftestFolding):<1> bool =
    ieq(f.preserve, 1)
        andalso ieq(f.leaf, 1)
        andalso ieq(f.delim, 1)
        andalso ieq(f.deep, 1)
        andalso ieq(f.shift, 1)
