fun selftest_word_select_at():<1> int = let
    var dw: Doc = doc_open()
    val txt = "hello   world\n\nİLK iğne\n"
    val () =
        (let
            val n = strlen_of(txt)
        in
            if strlen_fits(n) then
                doc_insert(dw, c_str_ptr(txt), n)
            else
                ()
        end)
    val ok1 = doc_select_word_at(dw, 2)
    val r1 = ok1 andalso ieq(doc_anchor(dw), 0) andalso ieq(doc_caret(dw), 5)
    val ok2 = doc_select_word_at(dw, 5)
    val r2 = ok2 andalso ieq(doc_anchor(dw), 0) andalso ieq(doc_caret(dw), 5)
    val ok3 = doc_select_word_at(dw, 10)
    val r3 = ok3 andalso ieq(doc_anchor(dw), 8) andalso ieq(doc_caret(dw), 13)
    val line2 = doc_line_start(dw, 2)
    val igne_st = arith_add(line2, 5)
    val ok4 = doc_select_word_at(dw, arith_add(igne_st, 2))
    val r4 =
        ok4 andalso ieq(doc_anchor(dw), igne_st) andalso ieq(doc_caret(dw), arith_add(igne_st, 5))
    val ok_sp = doc_select_word_at(dw, 6)
    val ok_empty = doc_select_word_at(dw, 14)
    val () = doc_free(dw)
in
    if r1 andalso r2 andalso r3 andalso r4 andalso not(ok_sp) andalso not(ok_empty) then
        1
    else
        0
end

implement doc_selftest() = let
    var d: Doc = doc_open()
    val @(kinds_a, kinds_b, kinds_c) = selftest_markdown_part(d)
    val layout = selftest_layout_part(d)
    val history = selftest_history_part()
    val delete = selftest_delete_part()
    val folding = selftest_folding_model()
    val w_ok = selftest_word_select_at()
    val () = doc_free(d)
    val passed = (
        if kinds_a_passed(kinds_a)
            andalso kinds_b_passed(kinds_b)
            andalso kinds_c_passed(kinds_c)
            andalso layout_passed(layout)
            andalso history_passed(history)
            andalso delete_passed(delete)
            andalso folding_passed(folding)
            andalso ieq(w_ok, 1)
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
    line: int,
    i: int(i),
    nn: int(n)
):<1> [r:int | r >= ~1; r < n] int(r) =
    if i >= nn then
        ~1
    else let
        val st = doc_node_start_at(d, i)
        val l = doc_line_of(d, st)
    in
        if ieq(l, line) andalso iand(doc_node_flags_at(d, i), FL_FOLDABLE) != 0 then
            i
        else
            line_node_foldable_left(d, line, i + 1, nn)
    end

fun line_node_foldable{n,t:nat}(d: !DocOf(n, t), line: int):<1> [r:int | r >= ~1; r < n] int(r) =
    line_node_foldable_left(d, line, 0, doc_node_count(d))

implement doc_line_node_foldable(d, line) = line_node_foldable(d, line)

fun dump_one_line{n,t:nat}(d: !DocOf(n, t), line: int):<1> void = let
    val st = doc_line_start(d, line)
    val step = doc_line_extent(d, line)
    val ni = line_node_foldable(d, line)
    val is_f = (if ige(ni, 0) then 1 else 0): int
    val fend = (
        case+ node_ix(doc_node_count(d), ni) of
        | @{found = true, at = k} => doc_node_fold_end_at(d, k)
        | @{found = false, at = _} => 0
    ): int
in
    println!("L", line, ": st=", st, " step=", step, " fold=", is_f, " end=", fend)
end

(* The lines [line, n) of n <= DOC_LINE_MAX: the lines left are the measure. *)
fun dump_lines_from{nD1,tD1:nat}{l,nl:nat | l <= nl; nl <= DOC_LINE_MAX} .<nl-l>. (
    d: !DocOf(nD1, tD1),
    line: int(l),
    n: int(nl)
):<1> void =
    if line < n then let
        val () = dump_one_line(d, line)
    in
        dump_lines_from(d, arith_add(line, 1), n)
    end else
        ()

fun test_toggle_one{n,t:nat}(d: !DocOf(n, t), line: [l:nat | l <= DOC_LINE_MAX] int(l)):<1> void =
    case+ node_ix(doc_node_count(d), line_node_foldable(d, line)) of
    | @{found = false, at = _} => ()
    | @{found = true, at = ni} => let
            val () = println!("--- TEST TOGGLE LINE ", line, " ---")
            val () = doc_toggle(d, ni)
            (* Stamps the line steps and folds the dump prints; the height is unused. *)
            val _ = doc_layout(d, 18)
            val () =
                println!("After fold: L", line, " coll=", toggle_int(doc_node_collapsed_at(d, ni)))
            val () = dump_one_line(d, line)
            val () = dump_one_line(d, arith_add(line, 1))
            val () = doc_toggle(d, ni)
            (* Stamps the line steps and folds the dump prints; the height is unused. *)
            val _ = doc_layout(d, 18)
            val () = println!(
                "After unfold: L",
                line,
                " coll=",
                toggle_int(doc_node_collapsed_at(d, ni))
            )
            val () = dump_one_line(d, line)
            val () = dump_one_line(d, arith_add(line, 1))
        in
        end

fun test_toggles_from{nD1,tD1:nat}{l,nl:nat | l <= nl; nl <= DOC_LINE_MAX} .<nl-l>. (
    d: !DocOf(nD1, tD1),
    line: int(l),
    n: int(nl)
):<1> void =
    if line < n then let
        val () = test_toggle_one(d, line)
    in
        test_toggles_from(d, arith_add(line, 1), n)
    end else
        ()

fun test_hierarchy{n,t:nat}(d: !DocOf(n, t)):<1> void = let
    val nn = doc_node_count(d)
in
    case+ node_ix(nn, line_node_foldable(d, 8)) of
    | @{found = false, at = _} => ()
    | @{found = true, at = n8} =>
        case+ node_ix(nn, line_node_foldable(d, 10)) of
        | @{found = false, at = _} => ()
        | @{found = true, at = n10} => let
                val () = println!("=== TEST HIERARCHY (H1 and H2) ===")
                val () = doc_toggle(d, n10)
                (* Stamps the line steps and folds the dump prints; the height is unused. *)
                val _ = doc_layout(d, 18)
                val () = println!(
                    "Step 1 (H2 folded): L10 coll=",
                    toggle_int(doc_node_collapsed_at(d, n10)),
                    " L11 step=",
                    doc_line_extent(d, 11)
                )
                val () = doc_toggle(d, n8)
                (* Stamps the line steps and folds the dump prints; the height is unused. *)
                val _ = doc_layout(d, 18)
                val () = println!(
                    "Step 2 (H1 folded): L8 coll=",
                    toggle_int(doc_node_collapsed_at(d, n8)),
                    " L9 step=",
                    doc_line_extent(d, 9),
                    " L10 step=",
                    doc_line_extent(d, 10)
                )
                val () = doc_toggle(d, n8)
                (* Stamps the line steps and folds the dump prints; the height is unused. *)
                val _ = doc_layout(d, 18)
                val () = println!(
                    "Step 3 (H1 unfolded): L8 coll=",
                    toggle_int(doc_node_collapsed_at(d, n8)),
                    " L9 step=",
                    doc_line_extent(d, 9),
                    " L10 coll=",
                    toggle_int(doc_node_collapsed_at(d, n10)),
                    " L11 step=",
                    doc_line_extent(d, 11)
                )
                val () = doc_toggle(d, n10)
                (* Stamps the line steps and folds the dump prints; the height is unused. *)
                val _ = doc_layout(d, 18)
                val () = println!(
                    "Step 4 (H2 unfolded): L10 coll=",
                    toggle_int(doc_node_collapsed_at(d, n10)),
                    " L11 step=",
                    doc_line_extent(d, 11)
                )
            in
            end
end

fun fold_dump_body{nD1,tD1:nat}(d: !DocOf(nD1, tD1), path: string):<1> void = let
    (* Stamps the line steps and folds the dump prints; the height is unused. *)
    val _ = doc_layout(d, 18)
    val nlines = doc_nlines(d)
    val nnodes = d_nnodes(d)
    val () = println!("=== FOLD DUMP: ", path, " lines=", nlines, " nodes=", nnodes, " ===")
    val () = dump_lines_from(d, 0, nlines)
    val () = test_toggles_from(d, 0, nlines)
in
    test_hierarchy(d)
end

implement doc_fold_dump(path, note) = let
    var d: Doc = doc_open()
    val () = doc_load_note(d, path, note)
    val () = fold_dump_body(d, path)
in
    doc_free(d)
end
