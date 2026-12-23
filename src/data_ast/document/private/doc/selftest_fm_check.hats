fun selftest_fm_check(work: &PendingWork >> _):<1> CheckPassed = let
    var d2: Doc = doc_open()
    val () = put_str(d2, "---\ntitle: x\n---\n")
    val fm = has_kind(d2, KFm, 0)
    val () = pending_work_join(work, doc_free(d2))
in
    fm
end

fun selftest_kinds_a{nD1,tD1:nat}(d: !DocOf(nD1, tD1), gap_ok: Toggle):<1> DocSelftestKindsA =
    @{
        gap = toggle_int(gap_ok),
        h = has_kind(d, KH1, 0),
        li = has_kind(d, KLi, 0),
        task = has_kind(d, KTask, 0),
        code = has_kind(d, KCode, 0)
    }

fn kinds_a_passed(k: DocSelftestKindsA):<1> bool =
    k.gap = 1 andalso k.h = 1 andalso k.li = 1 andalso k.task = 1 andalso k.code = 1

fun selftest_kinds_b{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> DocSelftestKindsB =
    @{
        table = has_kind(d, KTable, 0),
        quote = has_kind(d, KQuote, 0),
        wiki = has_kind(d, KWiki, 0),
        img = has_kind(d, KImage, 0),
        tag = has_kind(d, KTag, 0)
    }

fn kinds_b_passed(k: DocSelftestKindsB):<1> bool =
    k.table = 1 andalso k.quote = 1 andalso k.wiki = 1 andalso k.img = 1 andalso k.tag = 1

fun selftest_kinds_c{nD1,tD1:nat}(d: !DocOf(nD1, tD1), fm: CheckPassed):<1> DocSelftestKindsC =
    @{
        high = has_kind(d, KHigh, 0),
        math = has_kind(d, KMath, 0),
        mathb = has_kind(d, KMathb, 0),
        fndef = has_kind(d, KFndef, 0),
        fm = fm
    }

fn kinds_c_passed(k: DocSelftestKindsC):<1> bool =
    k.high = 1 andalso k.math = 1 andalso k.mathb = 1 andalso k.fndef = 1 andalso k.fm = 1

(* The three kind lines of the sample Markdown, in their order. *)
fun selftest_markdown_part(
    d: &Doc >> Doc,
    work: &PendingWork >> _
):<1> @(DocSelftestKindsA, DocSelftestKindsB, DocSelftestKindsC) = let
    val gap_ok = selftest_gap_check(d)
    val () = selftest_fill_markdown(d)
    val fm = selftest_fm_check(work)
    val k1 = selftest_kinds_a(d, toggle_of(gap_ok = 1))
    val k2 = selftest_kinds_b(d)
    val k3 = selftest_kinds_c(d, fm)
in
    @(k1, k2, k3)
end

fun selftest_fill_d3(d3: &Doc >> Doc):<1> void = let
    val () = fill_paras(d3, 100)
    val mid = arith_ndiv(doc_text_len(d3), 2)
    val () = doc_set_caret_move(d3, mid)
    val () = put_str(d3, "Z")
in
end

fun selftest_fold_flag{n,t:nat}(d: !DocOf(n, t), hi: NodeRef):<1> CheckPassed = let
    prval () = doc_bounds(d)
    val nn = doc_node_count(d)
in
    if hi < 0 then
        0
    else if hi >= nn then
        0
    else let
        val next = arith_add(hi, 1)
    in
        if next >= nn then
            0
        else if is_on(doc_node_collapsed_at(d, hi))
            andalso doc_node_extent_at(d, next) = llint_of_int(0)
        then
            1
        else
            0
    end
end

fun selftest_tagline_check(work: &PendingWork >> _):<1> CheckPassed = let
    var d4: Doc = doc_open()
    val () = put_str(d4, "#etiket/alt\n")
    val tl = (
        if has_kind(d4, KTag, 0) = 1 andalso doc_nnodes(d4) < 8 then
            1
        else
            0
    ): CheckPassed
    val () = pending_work_join(work, doc_free(d4))
in
    tl
end

fun selftest_column_check():<1> CheckPassed =
    (
        if column_w(1000) = 850
            andalso column_w(800) = 800
            andalso column_w(400) = 400
            andalso column_x(0, 1000) = 75
        then
            1
        else
            0
    )

fun selftest_layout_part{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    work: &PendingWork >> _
):<1> DocSelftestLayout = let
    var d3: Doc = doc_open()
    val () = selftest_fill_d3(d3)
    val sp = doc_span(d3)
    val inc = (
        if sp < 80 andalso doc_text_len(d3) > 500 then
            1
        else
            0
    ): CheckPassed
    val () = pending_work_join(work, doc_free(d3))
    val y0 = doc_layout(d, 18)
    val hi = first_heading(d, 0)
    val () = doc_toggle(d, hi)
    val y1 = doc_layout(d, 18)
    val folded = selftest_fold_flag(d, hi)
    val tagline = selftest_tagline_check(work)
    val col = selftest_column_check()
in
    @{span = sp, inc = inc, folded = folded, y0 = y0, y = y1, col = col, tl = tagline}
end

fn layout_passed(l: DocSelftestLayout):<1> bool =
    l.inc = 1 andalso l.folded = 1 andalso l.col = 1 andalso l.tl = 1

fun selftest_nav_check(work: &PendingWork >> _):<1> CheckPassed = let
    var d_nav: Doc = doc_open()
    val () = put_str(d_nav, "hello world anthracite\n")
    val () = doc_caret_step(d_nav, move_by(StepTextEnd))
    val end_c = doc_caret(d_nav)
    val () = doc_caret_step(d_nav, move_by(StepWordLeft))
    val w_left1 = doc_caret(d_nav)
    val () = doc_caret_step(d_nav, move_by(StepWordLeft))
    val w_left2 = doc_caret(d_nav)
    val () = doc_caret_step(d_nav, move_by(StepTextStart))
    val start_c = doc_caret(d_nav)
    val () = doc_caret_step(d_nav, move_by(StepWordRight))
    val w_right1 = doc_caret(d_nav)
    val () = doc_cut_step(d_nav, StepWordRight)
    val del_len = doc_text_len(d_nav)
    val () = pending_work_join(work, doc_free(d_nav))
in
    (
        if start_c = 0
            andalso end_c > 15
            andalso w_left1 < end_c
            andalso w_left2 < w_left1
            andalso w_right1 > 0
            andalso del_len < end_c
        then
            1
        else
            0
    )
end

fun selftest_undo_push_n{n:nat} .<n>. (rem: int(n), d: &Doc >> Doc):<1> void =
    if rem = 0 then
        ()
    else let
        val () = put_str(d, "x ")
    in
        selftest_undo_push_n(rem - 1, d)
    end

fun selftest_multiline_undo_check(work: &PendingWork >> _):<1> CheckPassed = let
    var d: Doc = doc_open()
    val () = put_str(d, "# H1\nline2\n")
    val () = put_str(d, "line3\n")
    val () = doc_undo(d)
    val u1 = doc_nlines(d) = 3 andalso doc_line_start(d, 2) <= doc_text_len(d)
    val () = doc_undo(d)
    val u2 = doc_text_len(d) = 0 andalso doc_nlines(d) = 1 andalso doc_line_start(d, 0) = 0
    val () = doc_redo(d)
    val r1 = doc_nlines(d) = 3 andalso doc_text_len(d) = 11
    val () = selftest_undo_push_n(40, d)
    val () = doc_undo(d)
    val nl_last = max(0, doc_nlines(d) - 1)
    val dlen = doc_text_len(d)
    val trim_ok = doc_line_start(d, nl_last) <= dlen
    val () = pending_work_join(work, doc_free(d))
in
    if u1 andalso u2 andalso r1 andalso trim_ok then
        1
    else
        0
end

fun selftest_history_part(work: &PendingWork >> _):<1> DocSelftestHistory = let
    var d5: Doc = doc_open()
    val () = put_str(d5, "deneme")
    val () = put_str(d5, " bir")
    val () = doc_undo(d5)
    val undo_ok = (if doc_text_len(d5) = 6 then 1 else 0): CheckPassed
    val () = doc_redo(d5)
    val redo_ok = (if doc_text_len(d5) = 10 then 1 else 0): CheckPassed
    val () = doc_set_caret_move(d5, 0)
    val () = doc_set_caret_extend(d5, 6)
    val () = doc_wrap(d5, "**", 2, "**", 2)
    val wrap_ok = (
        if byte_is(d5, 0, CHAR_STAR) andalso byte_is(d5, 1, CHAR_STAR) then
            1
        else
            0
    ): CheckPassed
    val () = pending_work_join(work, doc_free(d5))
    val ml_ok = selftest_multiline_undo_check(work)
    val nav_ok = selftest_nav_check(work)
in
    @{undo = undo_ok, redo = redo_ok, wrap = wrap_ok, nav = nav_ok, ml_undo = ml_ok}
end

fn history_passed(h: DocSelftestHistory):<1> bool =
    h.undo = 1 andalso h.redo = 1 andalso h.wrap = 1 andalso h.nav = 1 andalso h.ml_undo = 1

fun text_covers_left{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    i: int(i),
    nn: int(n),
    p: DocPos
):<1> bool =
    if i >= nn then
        false
    else if is_kind(doc_node_kind_at(d, i), KText)
        andalso doc_node_start_at(d, i) <= p
        andalso p < doc_node_end_at(d, i)
    then
        true
    else
        text_covers_left(d, i + 1, nn, p)

fun text_covers{n,t:nat}(d: !DocOf(n, t), p: DocPos):<1> bool = let
    prval () = doc_bounds(d)
    val nn = doc_node_count(d)
in
    text_covers_left(d, 0, nn, p)
end

(* Every byte position p in [p, t) is inside a text node: the bytes left (t - p) are the measure. *)
fun span_covered_from{n,t:nat}{p:nat | p <= t; t <= DOC_TEXT_MAX} .<t-p>. (
    d: !DocOf(n, t),
    p: int(p),
    tl: int(t)
):<1> bool =
    if p >= tl then
        true
    else if text_covers(d, p) then
        span_covered_from(d, arith_add(p, 1), tl)
    else
        false
