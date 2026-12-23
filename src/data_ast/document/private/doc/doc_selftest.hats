fun selftest_word_select_at(work: &PendingWork >> _):<1> CheckPassed = let
    var dw: Doc = doc_open()
    val txt = "hello   world\n\nİLK iğne\n"
    val () = (
        case+ strlen_of(txt) of
        | ~StrlenFits(n) => doc_insert(dw, c_str_ptr(txt), n)
        | ~StrlenTooLong() => ()
    )
    val ok1 = doc_select_word_at(dw, 2)
    val r1 = ok1 andalso doc_anchor(dw) = 0 andalso doc_caret(dw) = 5
    val ok2 = doc_select_word_at(dw, 5)
    val r2 = ok2 andalso doc_anchor(dw) = 0 andalso doc_caret(dw) = 5
    val ok3 = doc_select_word_at(dw, 10)
    val r3 = ok3 andalso doc_anchor(dw) = 8 andalso doc_caret(dw) = 13
    val line2 = doc_line_start(dw, 2)
    val igne_st = arith_add(line2, 5)
    val ok4 = doc_select_word_at(dw, arith_add(igne_st, 2))
    val r4 = ok4 andalso doc_anchor(dw) = igne_st andalso doc_caret(dw) = arith_add(igne_st, 5)
    val ok_sp = doc_select_word_at(dw, 6)
    val ok_empty = doc_select_word_at(dw, 14)
    val () = pending_work_join(work, doc_free(dw))
in
    if r1 andalso r2 andalso r3 andalso r4 andalso not(ok_sp) andalso not(ok_empty) then
        1
    else
        0
end

implement doc_selftest(work) = let
    var d: Doc = doc_open()
    val @(kinds_a, kinds_b, kinds_c) = selftest_markdown_part(d, work)
    val layout = selftest_layout_part(d, work)
    val history = selftest_history_part(work)
    val delete = selftest_delete_part(work)
    val folding = selftest_folding_model(work)
    val w_ok = selftest_word_select_at(work)
    val () = pending_work_join(work, doc_free(d))
    val passed = (
        if kinds_a_passed(kinds_a)
            andalso kinds_b_passed(kinds_b)
            andalso kinds_c_passed(kinds_c)
            andalso layout_passed(layout)
            andalso history_passed(history)
            andalso delete_passed(delete)
            andalso folding_passed(folding)
            andalso w_ok = 1
        then
            1
        else
            0
    ): [r:nat | r <= 1] int(r)
in
    @{
        passed = passed,
        kinds_a = kinds_a,
        kinds_b = kinds_b,
        kinds_c = kinds_c,
        layout = layout,
        history = history,
        delete = delete,
        folding = folding
    }
end

fun line_node_foldable_left{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    line: NodeRef,
    i: int(i),
    nn: int(n)
):<1> [r:int | r >= ~1; r < n] int(r) =
    if i >= nn then
        ~1
    else let
        val st = doc_node_start_at(d, i)
        val l = doc_line_of(d, st)
    in
        if l = line andalso doc_is_foldable(d, i) then
            i
        else
            line_node_foldable_left(d, line, i + 1, nn)
    end

implement doc_line_node_foldable(d, line) = line_node_foldable_left(d, line, 0, doc_node_count(d))
