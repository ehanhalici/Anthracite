fun doc_down_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): [p:nat | p <= tD1] int(p) = let
    prval () = doc_bounds(d)
    val c = d_caret(d)
    val line = doc_line_of(d, c)
    val n = d_nlines(d)
    val ls = line_pos(d, line)
    val next = arith_add(line, 1)
    val stop = drop_last(d, ls, line_finish(d, n, line), CHAR_LF)
    val total_cps = doc_codepoints(d, ls, stop)
    val cur_cps = doc_codepoints(d, ls, c)
    val wc = doc_get_wrap(d)
in
    if wc < arith_sub(total_cps, cur_cps) then
        doc_advance_cps(d, ls, stop, arith_add(cur_cps, wc))
    else if next >= n then
        doc_text_len(d)
    else
        next_line_target(d, n, next, arith_nmod(cur_cps, wc))
end

implement doc_up_move(d) = caret_move_to(d, doc_up_target(d))

implement doc_up_select(d) = d_set_caret(d, doc_up_target(d))

implement doc_down_move(d) = caret_move_to(d, doc_down_target(d))

implement doc_down_select(d) = d_set_caret(d, doc_down_target(d))

datatype CharClass =
      ClassBlank
    | ClassWord
    | ClassOther

fun class_code(c: CharClass): int =
    case+ c of
    | ClassBlank() => 0
    | ClassWord() => 1
    | ClassOther() => 2

fun is_class(a: CharClass, b: CharClass): bool = class_code(a) = class_code(b)

fun doc_char_class(b: int): CharClass =
    if b <= 32 then
        ClassBlank()
    else if (b >= 97 andalso b <= 122)
        orelse (b >= 65 andalso b <= 90)
        orelse (b >= 48 andalso b <= 57)
        orelse (b >= 128)
    then
        ClassWord()
    else
        ClassOther()

(* The class of the byte at p < t / right before 0 < e <= t: the byte exists by the type. *)
fun class_of_byte{n,t:nat}{p:nat | p < t}(d: !DocOf(n, t), p: int(p)): CharClass =
    doc_char_class(doc_byte_at(d, p))

(* The walks below move a position i <= t by character boundaries: back toward 0 (i is the
   measure, doc_cp_prev moves back at least one byte) or forward toward t (t - i is the measure,
   doc_cp_next moves forward at least one byte below t). *)
fun blank_back{n,t:nat}{i:nat | i <= t} .<i>. (
    d: !DocOf(n, t),
    i: int(i)
): [r:nat | r <= i] int(r) =
    if i <= 0 then
        i
    else if is_class(class_of_byte(d, arith_sub(i, 1)), ClassBlank) then
        blank_back(d, doc_cp_prev(d, i))
    else
        i

fun class_back{n,t:nat}{i:nat | i <= t} .<i>. (
    d: !DocOf(n, t),
    i: int(i),
    cls: CharClass
): [r:nat | r <= i] int(r) =
    if i <= 0 then
        i
    else if is_class(class_of_byte(d, arith_sub(i, 1)), cls) then
        class_back(d, doc_cp_prev(d, i), cls)
    else
        i

fun word_left_at{n,t:nat}{c:nat | c <= t}(d: !DocOf(n, t), c0: int(c)): [r:nat | r <= c] int(r) =
    if c0 <= 0 then
        0
    else let
        val i = blank_back(d, c0)
    in
        if i > 0 then
            class_back(d, i, class_of_byte(d, arith_sub(i, 1)))
        else
            i
    end

fun skip_class_run{n,t:nat}{i:nat | i <= t} .<t-i>. (
    d: !DocOf(n, t),
    i: int(i),
    len: int(t),
    cls: CharClass
): [r:nat | i <= r; r <= t] int(r) =
    if i >= len then
        i
    else if is_class(class_of_byte(d, i), cls) then
        skip_class_run(d, doc_cp_next(d, i), len, cls)
    else
        i

fun skip_blank_run{n,t:nat}{i:nat | i <= t} .<t-i>. (
    d: !DocOf(n, t),
    i: int(i),
    len: int(t)
): [r:nat | i <= r; r <= t] int(r) =
    if i >= len then
        i
    else let
        val b = doc_byte_at(d, i)
    in
        if is_class(doc_char_class(b), ClassBlank) andalso b <> CHAR_LF then
            skip_blank_run(d, doc_cp_next(d, i), len)
        else
            i
    end

(* A caret at the end stays there. *)
fun word_right_at{n,t:nat}{c:nat | c <= t}(
    d: !DocOf(n, t),
    c: int(c)
): [r:nat | c <= r; r <= t] int(r) = let
    val len = d_len(d)
in
    if c >= len then
        len
    else let
        val cls = class_of_byte(d, c)
    in
        if is_class(cls, ClassBlank) then
            skip_class_run(d, c, len, ClassBlank)
        else
            skip_blank_run(d, skip_class_run(d, c, len, cls), len)
    end
end

implement doc_word_left_move(d) = let
    val c = d_caret(d)
    val target = word_left_at(d, c)
in
    caret_move_to(d, target)
end

implement doc_word_left_select(d) = let
    val c = d_caret(d)
    val target = word_left_at(d, c)
in
    d_set_caret(d, target)
end

implement doc_word_right_move(d) = let
    val c = d_caret(d)
    val target = word_right_at(d, c)
in
    caret_move_to(d, target)
end

implement doc_word_right_select(d) = let
    val c = d_caret(d)
    val target = word_right_at(d, c)
in
    d_set_caret(d, target)
end

(* The character the word selection at p starts from, in the line [ls, le): the one at p when it
   is a word, else the one before it when that is a word, else either that is not blank; ~1 when
   both are blank or outside the line. *)
fun resolve_word_pos{n,t:nat}{ls,le,p:nat | ls <= t; le <= t; p <= t}(
    d: !DocOf(n, t),
    ls: int(ls),
    le: int(le),
    p: int(p)
): [r:int | ~1 <= r; r <= t] int(r) = let
    val at = (
        if p < le then
            class_of_byte(d, p)
        else
            ClassBlank()
    ): CharClass
    val before = (
        if p > ls then
            class_of_byte(d, arith_sub(p, 1))
        else
            ClassBlank()
    ): CharClass
in
    if is_class(at, ClassWord) then
        p
    else if is_class(before, ClassWord) then
        max(ls, doc_cp_prev(d, p))
    else if not(is_class(at, ClassBlank)) then
        p
    else if not(is_class(before, ClassBlank)) then
        max(ls, doc_cp_prev(d, p))
    else
        ~1
end

(* i walks toward ls (start) or le (end): the distance is the metric. *)
fun word_span_start{n,t:nat}{ls,i:nat | ls <= i; i <= t} .<i-ls>. (
    d: !DocOf(n, t),
    ls: int(ls),
    i: int(i),
    cls: CharClass
): [r:nat | r <= i] int(r) =
    if i <= ls then
        i
    else if is_class(doc_char_class(doc_byte_at(d, i - 1)), cls) then let
        val p = doc_cp_prev(d, i)
    in
        if p <= ls then
            ls
        else if p < i then
            word_span_start(d, ls, p, cls)
        else
            i
    end else
        i

fun word_span_end{n,t:nat}{le,i:nat | i <= le; le <= t} .<le-i>. (
    d: !DocOf(n, t),
    le: int(le),
    i: int(i),
    cls: CharClass
): [r:nat | r <= t] int(r) =
    if i >= le then
        i
    else if is_class(doc_char_class(doc_byte_at(d, i)), cls) then let
        val nx = doc_cp_next(d, i)
    in
        if nx >= le then
            le
        else if nx > i then
            word_span_end(d, le, nx, cls)
        else
            i
    end else
        i

implement doc_select_word_at(d, pos) = let
    (* clamp: the word position is clipped to the text window [0, length] *)
    val p = text_pos(doc_text_len(d), pos)
    val n = d_nlines(d)
    val line = doc_line_of(d, p)
    val ls = line_pos(d, line)
    val end_lf = drop_last(d, ls, line_finish(d, n, line), CHAR_LF)
    val le = drop_last(d, ls, end_lf, CHAR_CR)
    val at = resolve_word_pos(d, ls, le, max(ls, min(p, le)))
in
    if at < ls then
        false
    else if at >= le then
        false
    else let
        val cls = class_of_byte(d, at)
        val first = word_span_start(d, ls, at, cls)
        val finish = word_span_end(d, le, at, cls)
    in
        if first < finish then let
            val () = caret_move_to(d, first)
            val () = d_set_caret(d, finish)
        in
            true
        end else
            false
    end
end

implement doc_del_word_left(d) = let
    val () = doc_record(d, OpBreak)
    val sel = doc_selection(d)
in
    if sel.start < sel.finish then
        remove_cut(d, sel.start, sel.finish)
    else let
        val c = d_caret(d)
        val target = word_left_at(d, c)
    in
        if target < c then
            remove_cut(d, target, c)
        else
            ()
    end
end

implement doc_del_word_right(d) = let
    val () = doc_record(d, OpBreak)
    val sel = doc_selection(d)
in
    if sel.start < sel.finish then
        remove_cut(d, sel.start, sel.finish)
    else let
        val c = d_caret(d)
        val target = word_right_at(d, c)
    in
        if target > c then
            remove_cut(d, c, target)
        else
            ()
    end
end

implement doc_doc_start_move(d) = caret_move_to(d, 0)

implement doc_doc_start_select(d) = d_set_caret(d, 0)

implement doc_doc_end_move(d) = caret_move_to(d, d_len(d))

implement doc_doc_end_select(d) = d_set_caret(d, d_len(d))

(* nlines caret motions: the motions left are the measure. *)
fun page_up_move_n{nD1,tD1:nat}{k:nat} .<k>. (d: !DocOf(nD1, tD1), k: int(k)): void =
    if k > 0 then let
        val () = doc_up_move(d)
    in
        page_up_move_n(d, arith_sub(k, 1))
    end else
        ()

implement doc_page_up_move(d, nlines) = let
    val lines = airlock_int(nlines)
in
    if lines >= 0 then
        page_up_move_n(d, lines)
    else
        println!("event=page_up_move status=rejected reason=negative_lines lines=", nlines)
end

(* nlines caret motions: the motions left are the measure. *)
fun page_up_select_n{nD1,tD1:nat}{k:nat} .<k>. (d: !DocOf(nD1, tD1), k: int(k)): void =
    if k > 0 then let
        val () = doc_up_select(d)
    in
        page_up_select_n(d, arith_sub(k, 1))
    end else
        ()

implement doc_page_up_select(d, nlines) = let
    val lines = airlock_int(nlines)
in
    if lines >= 0 then
        page_up_select_n(d, lines)
    else
        println!("event=page_up_select status=rejected reason=negative_lines lines=", nlines)
end

(* nlines caret motions: the motions left are the measure. *)
fun page_down_move_n{nD1,tD1:nat}{k:nat} .<k>. (d: !DocOf(nD1, tD1), k: int(k)): void =
    if k > 0 then let
        val () = doc_down_move(d)
    in
        page_down_move_n(d, arith_sub(k, 1))
    end else
        ()

implement doc_page_down_move(d, nlines) = let
    val lines = airlock_int(nlines)
in
    if lines >= 0 then
        page_down_move_n(d, lines)
    else
        println!("event=page_down_move status=rejected reason=negative_lines lines=", nlines)
end

(* Paragraph motion. A blank line holds only bytes up to the space (CR and tab included) before
   its line feed; the walk over its bytes goes from the start toward the end of the line (the
   distance to the text end is the measure). *)
fun para_span_blank{n,t:nat}{i:nat | i <= t} .<t-i>. (
    d: !DocOf(n, t),
    i: int(i),
    t: int(t),
    le: int
): bool =
    if i >= t then
        true
    else if i < le then (
        if doc_byte_at(d, i) <= CHAR_SPACE then
            para_span_blank(d, doc_cp_next(d, i), t, le)
        else
            false
    ) else
        true

(* Whether line (of n) holds nothing but blanks. *)
fun para_line_blank{nD1,tD1,n,l:nat | n <= DOC_LINE_MAX; l <= n}(
    d: !DocOf(nD1, tD1),
    line: int(l),
    n: int(n)
): bool = let
    val from = line_pos(d, line)
    val le = line_finish(d, n, line)
in
    para_span_blank(d, from, doc_text_len(d), le)
end

(* Down: the first line at or after j that is not blank / that is blank; n when there is none.
   The lines left are the measure. *)
fun para_skip_down{nD1,tD1:nat}{n,j:nat | j <= n; n <= DOC_LINE_MAX} .<n-j>. (
    d: !DocOf(nD1, tD1),
    n: int(n),
    j: int(j)
): [r:nat | j <= r; r <= n] int(r) =
    if j >= n then
        j
    else if para_line_blank(d, j, n) then
        para_skip_down(d, n, arith_add(j, 1))
    else
        j

fun para_find_down{nD1,tD1:nat}{n,j:nat | j <= n; n <= DOC_LINE_MAX} .<n-j>. (
    d: !DocOf(nD1, tD1),
    n: int(n),
    j: int(j)
): [r:nat | j <= r; r <= n] int(r) =
    if j < n then (
        if para_line_blank(d, j, n) then
            j
        else
            para_find_down(d, n, arith_add(j, 1))
    ) else
        j

(* Up: the lines above i (line i - 1 first) are the measure; the result r is 0 when no line
   qualifies, else line r - 1 is the one. *)
fun para_skip_up{nD1,tD1,n:nat | n <= DOC_LINE_MAX}{i:nat | i <= n} .<i>. (
    d: !DocOf(nD1, tD1),
    n: int(n),
    i: int(i)
): [r:nat | r <= i] int(r) =
    if i <= 0 then
        i
    else if para_line_blank(d, arith_sub(i, 1), n) then
        para_skip_up(d, n, arith_sub(i, 1))
    else
        i

fun para_find_up{nD1,tD1,n:nat | n <= DOC_LINE_MAX}{i:nat | i <= n} .<i>. (
    d: !DocOf(nD1, tD1),
    n: int(n),
    i: int(i)
): [r:nat | r <= i] int(r) =
    if i > 0 then (
        if para_line_blank(d, arith_sub(i, 1), n) then
            i
        else
            para_find_up(d, n, arith_sub(i, 1))
    ) else
        i

(* From the caret line: past the blank run it stands in, to the next blank line; the end of the
   text when the lines run out. *)
fun para_down_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): [p:nat | p <= tD1] int(p) = let
    val n = d_nlines(d)
    val line = doc_line_of(d, d_caret(d))
in
    case+ node_ix(n, line) of
    | @{found = true, at = k} => let
            val j = para_find_down(d, n, para_skip_down(d, n, k))
        in
            if j < n then line_pos(d, j) else d_len(d)
        end
    | @{found = false, at = _} => d_len(d)
end

(* The same upward; the start of the text when the lines run out. *)
fun para_up_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): [p:nat | p <= tD1] int(p) = let
    val n = d_nlines(d)
    val line = doc_line_of(d, d_caret(d))
in
    case+ node_ix(n, line) of
    | @{found = true, at = k} => let
            val r = para_find_up(d, n, para_skip_up(d, n, arith_add(k, 1)))
        in
            if r > 0 then line_pos(d, arith_sub(r, 1)) else 0
        end
    | @{found = false, at = _} => 0
end

implement doc_para_up_move(d) = caret_move_to(d, para_up_target(d))

implement doc_para_up_select(d) = d_set_caret(d, para_up_target(d))

implement doc_para_down_move(d) = caret_move_to(d, para_down_target(d))

implement doc_para_down_select(d) = d_set_caret(d, para_down_target(d))
