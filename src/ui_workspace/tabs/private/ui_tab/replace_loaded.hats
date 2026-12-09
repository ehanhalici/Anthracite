fun replace_loaded(ts: Tabs, idx: int, doc: Doc, path: Buf): Tabs = let
    var title = buf_make(REPLACE_LOADED_TITLE_INITIAL_BYTES)
    val () = base_name_no_md(path, title)
in
    tabs_replace(ts, idx, doc, path, title)
end

(* A tab opened at idx replaces tab idx when there is one, else it is appended. *)
fun open_doc_at(ts: Tabs, idx: int, doc: Doc, path: Buf): Tabs =
    if ige(idx, 0) andalso ilt(idx, tabs_len(ts)) then
        replace_loaded(ts, idx, doc, path)
    else
        open_loaded(ts, doc, path)

fun note_plan(path: !Buf, use_kept: bool): [s:nat | s <= 1] TabOpen(s) =
    case+ toggle_of(use_kept) of
    | On() => TabOpenKept(NeedStamp(need_path_of(path)))
    | Off() => TabOpenNote(NeedNote(need_path_of(path)))

implement tab_open_plan(path, use_kept) =
    case+ image_by_name(path) of
    | ~Some_vt(image) =>
        if image then
            TabOpenCheck(NeedNoteState(need_path_of(path), false))
        else
            note_plan(path, use_kept)
    | ~None_vt() => TabOpenCheck(NeedNoteState(need_path_of(path), true))

fun blank_doc(clock: Clock): Doc = let
    var d: Doc = doc_open()
    val () = doc_set_clock(d, clock)
in
    d
end

(* An image tab holds no text: it opens when its file is there. *)
implement tabs_open_checked(clock, ts, idx, path, use_kept, a) = let
    val s = answer_note_state(a)
in
    if image_by_state(path, s) then (
        if s.exists then
            TabOpenedDone(open_doc_at(ts, idx, blank_doc(clock), path))
        else let
            val () = buf_free(path)
        in
            TabOpenedDone(ts)
        end
    ) else let
        val next = note_plan(path, use_kept)
    in
        TabOpenedAsk(ts, path, next)
    end
end

implement tabs_open_note(clock, ts, idx, path, a) = let
    var doc: Doc = doc_open()
    val () = doc_set_clock(doc, clock)
    val ok = doc_load_read_checked(doc, buffer_c_string(path), answer_note(a))
    val dd = doc
in
    if ok then
        open_doc_at(ts, idx, dd, path)
    else let
        val () = doc_free(dd)
        val () = buf_free(path)
    in
        ts
    end
end

(* In place: unlinks cell i and returns it as a one-element list (TNil() past the end). *)
fun tabs_detach_at{n,i:nat} .<n>. (ts: &TabList(n) >> [m:nat] TabList(m), i: int(i)): Tabs =
    case+ ts of
    | TNil() => TNil()
    | @TCons(_, _, _, _, rest) =>
        if i = 0 then let
            val tail = rest
            val () = rest := TNil()
            prval () = fold@(ts)
            val one = ts
            val () = ts := tail
        in
            one
        end else let
            val one = tabs_detach_at(rest, i - 1)
            prval () = fold@(ts)
        in
            one
        end

implement tabs_detach(ts, i) = let
    val k = tab_ix(i)
in
    if k >= 0 then let
        var cells = ts
        val one = tabs_detach_at(cells, k)
    in
        PAIR(one, cells)
    end else
        PAIR(TNil(), ts)
end

implement tabs_link(one, ts) =
    case+ one of
    | ~TNil() => ts
    | ~TCons(doc, path, title, sc, rest) => let
            val () = tabs_free(rest)
        in
            TCons(doc, path, title, sc, ts)
        end

(* In place: links one in front of position i (at the end past it), as tabs_link. *)
fun tabs_insert_at{n,k,i:nat} .<n>. (
    ts: &TabList(n) >> [m:nat] TabList(m),
    i: int(i),
    one: TabList(k)
): void =
    if i = 0 then let
        val cells = ts
    in
        ts := tabs_link(one, cells)
    end else
        case+ ts of
        | ~TNil() => ts := one
        | @TCons(_, _, _, _, rest) => let
                val () = tabs_insert_at(rest, i - 1, one)
                prval () = fold@(ts)
            in
                ()
            end

(* In place: one goes after the last cell. *)
fun tabs_insert_end{n,k:nat} .<n>. (ts: &TabList(n) >> [m:nat] TabList(m), one: TabList(k)): void =
    case+ ts of
    | ~TNil() => ts := one
    | @TCons(_, _, _, _, rest) => let
            val () = tabs_insert_end(rest, one)
            prval () = fold@(ts)
        in
            ()
        end

fun tabs_insert_last(ts: Tabs, one: Tabs): Tabs = let
    var cells = ts
    val () = tabs_insert_end(cells, one)
in
    cells
end

(* A negative i names no place before a tab: one goes at the end. *)
implement tabs_insert(ts, i, one) = let
    val k = tab_ix(i)
in
    if k >= 0 then let
        var cells = ts
        val () = tabs_insert_at(cells, k, one)
    in
        cells
    end else
        tabs_insert_last(ts, one)
end

implement tabs_move(ts, from_i, to_i) =
    if ieq(from_i, to_i) then
        ts
    else let
        val n = tabs_len(ts)
    in
        if from_i >= 0 andalso from_i < n andalso to_i >= 0 andalso to_i < n then let
            val+ ~PAIR(one, rest) = tabs_detach(ts, from_i)
        in
            tabs_insert(rest, to_i, one)
        end else
            ts
    end

fun clone_doc{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): Doc = let
    var d2: Doc = doc_open()
    val () = doc_set_clock(d2, doc_clock(d))
    var text = buf_make(doc_text_len(d) + 16)
    val () = doc_text(d, text)
    val () = doc_insert(d2, buf_ptr(text), buf_len(text))
    val () = buf_free(text)
    val () = doc_set_caret_move(d2, doc_caret(d))
    val () = doc_set_md(d2, doc_is_md(d))
in
    d2
end

fun clone_buf(src: !Buf): Buf = let
    val len = buf_len(src)
    var dst = buf_make(len + 16)
    val () = buffer_append_range(dst, src, 0, len)
    val res = dst
in
    res
end

(* A copy of tab idx is appended after the last tab. *)
fun tabs_clone_at{n,i:nat} .<n>. (ts: &TabList(n) >> [m:nat] TabList(m), idx: int(i)): void =
    case+ ts of
    | TNil() => ()
    | @TCons(doc, path, title, sc, rest) =>
        if idx = 0 then let
            val () = tabs_append_at(rest, clone_doc(doc), clone_buf(path), clone_buf(title), sc)
            prval () = fold@(ts)
        in
            ()
        end else let
            val () = tabs_clone_at(rest, idx - 1)
            prval () = fold@(ts)
        in
            ()
        end

implement tabs_clone_tab(ts, idx) = let
    val i = tab_ix(idx)
in
    if i >= 0 then let
        var cells = ts
        val () = tabs_clone_at(cells, i)
    in
        cells
    end else
        ts
end

implement tabs_toggle(ts, idx, ni) = let
    implement tab_at$work<>(doc, path, title, scroll) =
        if ige(ni, 0) then doc_toggle(doc, ni) else ()
in
    tabs_at<>(ts, idx)
end

implement tabs_toggle_deep(ts, idx, ni) = let
    implement tab_at$work<>(doc, path, title, scroll) =
        if ige(ni, 0) then
            doc_toggle_deep(doc, ni)
        else
            ()
in
    tabs_at<>(ts, idx)
end

implement tabs_toggle_task(ts, idx, ni) = let
    implement tab_at$work<>(doc, path, title, scroll) =
        if ige(ni, 0) then
            doc_toggle_task(doc, ni)
        else
            ()
in
    tabs_at<>(ts, idx)
end

(* The jump to line target (of nl lines), col bytes into it, with a match of mlen bytes after
   it. *)
fun doc_jump_at{nD1,tD1:nat}{t,n:nat | t < n; n <= DOC_LINE_MAX}(
    d: !DocOf(nD1, tD1),
    target: int(t),
    nl: int(n),
    col: int,
    mlen: int,
    now: Instant
): void = let
    val ls = doc_line_start(d, target)
    val finish = (
        if target + 1 < nl then
            doc_line_start(d, target + 1)
        else
            doc_text_len(d)
    ): [s:nat] int(s)
    val room = finish - ls
in
    if room < 0 then
        println!("event=tab_jump status=rejected reason=line_end_before_start line=", target)
    else let
        val caret = iadd(ls, imin(room, col))
        val mend = iadd(caret, imin(isub(finish, caret), mlen))
        val () = doc_reveal(d, caret)
        val () = doc_set_caret_move(d, caret)
        val () = doc_request_jump(d, target)
        val () = doc_set_flash_span(d, target, caret, mend, now + UI_NAVIGATION_FLASH_NS)
    in
    end
end

fun jump_rejected_negative(line: int, col: int, mlen: int): void =
    println!(
        "event=tab_jump status=rejected reason=negative_argument line=",
        line,
        " col=",
        col,
        " mlen=",
        mlen
    )

fun doc_jump_loc{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    line: int,
    col: int,
    mlen: int,
    now: Instant
): void = let
    val nl = doc_nlines(d)
    val l = tab_ix(line)
in
    if l < 0 then
        jump_rejected_negative(line, col, mlen)
    else if ilt(col, 0) orelse ilt(mlen, 0) then
        jump_rejected_negative(line, col, mlen)
    else if nl = 0 then
        println!("event=tab_jump status=rejected reason=document_without_lines")
    else if l < nl then
        doc_jump_at(d, l, nl, col, mlen, now)
    else
        doc_jump_at(d, nl - 1, nl, col, mlen, now)
end
