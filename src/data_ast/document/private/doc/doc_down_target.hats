fun doc_down_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int = let
    val c = d_caret(d)
    val line = doc_line_of(d, c)
    val n = d_nlines(d)
    val ls = doc_line_start(d, line)
    val en0 =
        if iadd(line, 1) < n then
            doc_line_start(d, iadd(line, 1))
        else
            d_len(d)
    val stop0 =
        if igt(en0, ls) andalso byte_before_is(d, en0, CHAR_LF) then
            isub(en0, 1)
        else
            en0
    val total_cps = doc_codepoints(d, ls, stop0)
    val cur_cps = doc_codepoints(d, ls, c)
    val wc = doc_get_wrap(d)
    val col_cps = (if wc > 0 then imod(cur_cps, wc) else cur_cps): int
    val down_cps = iadd(cur_cps, wc)
in
    if wc > 0 andalso ilt(down_cps, total_cps) then
        doc_advance_cps(d, ls, stop0, down_cps)
    else if iadd(line, 1) >= n then
        d_len(d)
    else
        next_line_target(d, n, iadd(line, 1), col_cps, wc)
end

implement doc_up_move(d) = doc_set_caret_move(d, doc_up_target(d))

implement doc_up_select(d) = doc_set_caret_extend(d, doc_up_target(d))

implement doc_down_move(d) = doc_set_caret_move(d, doc_down_target(d))

implement doc_down_select(d) = doc_set_caret_extend(d, doc_down_target(d))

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

(* The class of the byte at / right before a position; none when the text has no such byte. *)
fun class_at{n,t:nat}(d: !DocOf(n, t), p: int): Option_vt(CharClass) =
    case+ text_ix(doc_text_len(d), p) of
    | @{found = true, at = q} => Some_vt(doc_char_class(doc_byte_at(d, q)))
    | @{found = false, at = _} => None_vt()

fun class_before{n,t:nat}(d: !DocOf(n, t), e: int): Option_vt(CharClass) =
    case+ text_ix(doc_text_len(d) + 1, e) of
    | @{found = true, at = q} =>
        if q >= 1 then
            Some_vt(doc_char_class(doc_byte_at(d, q - 1)))
        else
            None_vt()
    | @{found = false, at = _} => None_vt()

fun class_at_is{n,t:nat}(d: !DocOf(n, t), p: int, cls: CharClass): bool =
    case+ class_at(d, p) of
    | ~Some_vt(c) => is_class(c, cls)
    | ~None_vt() => false

fun class_at_isnt{n,t:nat}(d: !DocOf(n, t), p: int, cls: CharClass): bool =
    case+ class_at(d, p) of
    | ~Some_vt(c) => not(is_class(c, cls))
    | ~None_vt() => false

fun class_before_is{n,t:nat}(d: !DocOf(n, t), e: int, cls: CharClass): bool =
    case+ class_before(d, e) of
    | ~Some_vt(c) => is_class(c, cls)
    | ~None_vt() => false

fun class_before_isnt{n,t:nat}(d: !DocOf(n, t), e: int, cls: CharClass): bool =
    case+ class_before(d, e) of
    | ~Some_vt(c) => not(is_class(c, cls))
    | ~None_vt() => false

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
    if i > 0 then (
        if is_class(class_of_byte(d, arith_sub(i, 1)), ClassBlank) then
            blank_back(d, doc_cp_prev(d, i))
        else
            i
    ) else
        i

fun class_back{n,t:nat}{i:nat | i <= t} .<i>. (
    d: !DocOf(n, t),
    i: int(i),
    cls: CharClass
): [r:nat | r <= i] int(r) =
    if i > 0 then (
        if is_class(class_of_byte(d, arith_sub(i, 1)), cls) then
            class_back(d, doc_cp_prev(d, i), cls)
        else
            i
    ) else
        i

fun word_left_at{n,t:nat}{c:nat | c <= t}(d: !DocOf(n, t), c0: int(c)): int =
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

(* A caret outside the text does not move (a negative one goes to 0). *)
fun word_left_pos{n,t:nat}(d: !DocOf(n, t), cur: int): int =
    case+ text_ix(doc_text_len(d) + 1, cur) of
    | @{found = true, at = c0} => word_left_at(d, c0)
    | @{found = false, at = _} => if cur <= 0 then 0 else cur

fun skip_class_run{n,t:nat}{i:nat | i <= t} .<t-i>. (
    d: !DocOf(n, t),
    i: int(i),
    len: int(t),
    cls: CharClass
): [r:nat | i <= r; r <= t] int(r) =
    if i < len then (
        if is_class(class_of_byte(d, i), cls) then
            skip_class_run(d, doc_cp_next(d, i), len, cls)
        else
            i
    ) else
        i

fun skip_blank_run{n,t:nat}{i:nat | i <= t} .<t-i>. (
    d: !DocOf(n, t),
    i: int(i),
    len: int(t)
): [r:nat | i <= r; r <= t] int(r) =
    if i < len then let
        val b = doc_byte_at(d, i)
    in
        if is_class(doc_char_class(b), ClassBlank) andalso b <> CHAR_LF then
            skip_blank_run(d, doc_cp_next(d, i), len)
        else
            i
    end else
        i

(* A caret at or past the end goes to the end; a negative one too (it has no class). *)
fun word_right_pos{n,t:nat}(d: !DocOf(n, t), cur: int): int = let
    val len = d_len(d)
in
    case+ text_ix(len, cur) of
    | @{found = false, at = _} => len
    | @{found = true, at = p} => let
            val cls = class_of_byte(d, p)
        in
            if is_class(cls, ClassBlank) then
                skip_class_run(d, p, len, ClassBlank)
            else
                skip_blank_run(d, skip_class_run(d, p, len, cls), len)
        end
end

implement doc_word_left_move(d) = let
    val c = d_caret(d)
    val target = word_left_pos(d, c)
in
    doc_set_caret_move(d, target)
end

implement doc_word_left_select(d) = let
    val c = d_caret(d)
    val target = word_left_pos(d, c)
in
    doc_set_caret_extend(d, target)
end

implement doc_word_right_move(d) = let
    val c = d_caret(d)
    val target = word_right_pos(d, c)
in
    doc_set_caret_move(d, target)
end

implement doc_word_right_select(d) = let
    val c = d_caret(d)
    val target = word_right_pos(d, c)
in
    doc_set_caret_extend(d, target)
end

fun doc_line_stop{n,t:nat}(d: !DocOf(n, t), line: int, ls: int): int = let
    val n = d_nlines(d)
    val e0 =
        if ilt(iadd(line, 1), n) then
            doc_line_start(d, iadd(line, 1))
        else
            d_len(d)
    val e1 =
        if igt(e0, ls) andalso byte_before_is(d, e0, CHAR_LF) then
            isub(e0, 1)
        else
            e0
in
    if igt(e1, ls) andalso byte_before_is(d, e1, CHAR_CR) then
        isub(e1, 1)
    else
        e1
end

fun resolve_word_pos{n,t:nat}(d: !DocOf(n, t), ls: int, le: int, p: int): int =
    if ilt(p, le) andalso class_at_is(d, p, ClassWord) then
        p
    else if igt(p, ls) andalso class_before_is(d, p, ClassWord) then
        imax(ls, prev_pos(d, p))
    else if ilt(p, le) andalso class_at_isnt(d, p, ClassBlank) then
        p
    else if igt(p, ls) andalso class_before_isnt(d, p, ClassBlank) then
        imax(ls, prev_pos(d, p))
    else
        ~1

(* i walks toward ls (start) or le (end): the distance is the metric. *)
fun word_span_start{n,t:nat}{ls,i:nat | ls <= i; i <= t} .<i-ls>. (
    d: !DocOf(n, t),
    ls: int(ls),
    i: int(i),
    cls: CharClass
): int =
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
): int =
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

fun select_word_span{n,t:nat}(d: !DocOf(n, t), ls0: int, le0: int, wp0: int): bool = let
    val tl = doc_text_len(d)
    val [ls:int] ls = airlock_int(ls0)
    val [wp:int] wp = airlock_int(wp0)
in
    case+ text_ix(tl + 1, le0) of
    | @{found = false, at = _} => false
    | @{found = true, at = le} =>
        if ls >= 0 then (
            if wp >= ls then (
                if wp < le then let
                    val cls = doc_char_class(doc_byte_at(d, wp))
                    val w_start = word_span_start(d, ls, wp, cls)
                    val w_end = word_span_end(d, le, wp, cls)
                in
                    if igt(w_end, w_start) then (
                        doc_set_caret_move(d, w_start);
                        doc_set_caret_extend(d, w_end);
                        true
                    ) else
                        false
                end else
                    false
            ) else
                false
        ) else
            false
end

implement doc_select_word_at(d, pos) = let
    val len = d_len(d)
    (* clamp: the word position is clipped to the text window [0, length] *)
    val p0 = imax(0, imin(pos, len))
    val line = doc_line_of(d, p0)
    val ls = doc_line_start(d, line)
    val le = doc_line_stop(d, line, ls)
    val wp = resolve_word_pos(d, ls, le, imax(ls, imin(p0, le)))
in
    select_word_span(d, ls, le, wp)
end

implement doc_del_word_left(d) = let
    val () = doc_record(d, OpBreak)
    var a: int = 0
    var b: int = 0
    val () = sel_span(d, a, b)
in
    if igt(b, a) then
        remove_between(d, a, b)
    else let
        val c = d_caret(d)
        val target = word_left_pos(d, c)
    in
        if target < c then
            remove_between(d, target, c)
        else
            ()
    end
end

implement doc_del_word_right(d) = let
    val () = doc_record(d, OpBreak)
    var a: int = 0
    var b: int = 0
    val () = sel_span(d, a, b)
in
    if igt(b, a) then
        remove_between(d, a, b)
    else let
        val c = d_caret(d)
        val target = word_right_pos(d, c)
    in
        if target > c then
            remove_between(d, c, target)
        else
            ()
    end
end

implement doc_doc_start_move(d) = doc_set_caret_move(d, 0)

implement doc_doc_start_select(d) = doc_set_caret_extend(d, 0)

implement doc_doc_end_move(d) = doc_set_caret_move(d, d_len(d))

implement doc_doc_end_select(d) = doc_set_caret_extend(d, d_len(d))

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
    if i < t then (
        if i < le then (
            if doc_byte_at(d, i) <= CHAR_SPACE then
                para_span_blank(d, doc_cp_next(d, i), t, le)
            else
                false
        ) else
            true
    ) else
        true

(* Whether line (of n) holds nothing but blanks. *)
fun para_line_blank{nD1,tD1,n,l:nat | n <= DOC_LINE_MAX; l <= n}(
    d: !DocOf(nD1, tD1),
    line: int(l),
    n: int(n)
): bool = let
    val len = doc_text_len(d)
    val ls = doc_line_start(d, line)
    val le =
        if line < arith_sub(n, 1) then
            doc_line_start(d, arith_add(line, 1))
        else
            len
in
    case+ text_ix(arith_add(len, 1), ls) of
    | @{found = true, at = p} => para_span_blank(d, p, len, le)
    | @{found = false, at = _} => true
end

(* Down: the first line at or after j that is not blank / that is blank; n when there is none.
   The lines left are the measure. *)
fun para_skip_down{nD1,tD1:nat}{n,j:nat | j <= n; n <= DOC_LINE_MAX} .<n-j>. (
    d: !DocOf(nD1, tD1),
    n: int(n),
    j: int(j)
): [r:nat | j <= r; r <= n] int(r) =
    if j < n then (
        if para_line_blank(d, j, n) then
            para_skip_down(d, n, arith_add(j, 1))
        else
            j
    ) else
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
    if i > 0 then (
        if para_line_blank(d, arith_sub(i, 1), n) then
            para_skip_up(d, n, arith_sub(i, 1))
        else
            i
    ) else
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
fun para_down_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int = let
    val n = d_nlines(d)
    val line = doc_line_of(d, d_caret(d))
in
    case+ node_ix(n, line) of
    | @{found = true, at = k} => let
            val j = para_find_down(d, n, para_skip_down(d, n, k))
        in
            if j < n then doc_line_start(d, j) else d_len(d)
        end
    | @{found = false, at = _} => d_len(d)
end

(* The same upward; the start of the text when the lines run out. *)
fun para_up_target{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int = let
    val n = d_nlines(d)
    val line = doc_line_of(d, d_caret(d))
in
    case+ node_ix(n, line) of
    | @{found = true, at = k} => let
            val r = para_find_up(d, n, para_skip_up(d, n, arith_add(k, 1)))
        in
            if r > 0 then
                doc_line_start(d, arith_sub(r, 1))
            else
                0
        end
    | @{found = false, at = _} => 0
end

implement doc_para_up_move(d) = doc_set_caret_move(d, para_up_target(d))

implement doc_para_up_select(d) = doc_set_caret_extend(d, para_up_target(d))

implement doc_para_down_move(d) = doc_set_caret_move(d, para_down_target(d))

implement doc_para_down_select(d) = doc_set_caret_extend(d, para_down_target(d))
