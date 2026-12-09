fun visual_release(slot: Option_vt(VisualRows)): void =
    case+ slot of
    | ~None_vt() => ()
    | ~Some_vt(rows) => visual_rows_dispose(rows)

implement doc_identity(d) =
    case+ d of
    | @DOC(s) => let
            val identity = gap_ptr(s.gap)
            prval () = fold@(d)
        in
            identity
        end

implement doc_request_jump(d, line) =
    case+ d of
    | @DOC(s) => let
            val () = s.pending_jump := line
        in
            fold@(d)
        end

implement doc_take_jump(d) =
    case+ d of
    | @DOC(s) => let
            val line = stored_ref("pending_jump", s.pending_jump)
            val () = s.pending_jump := ~1
            prval () = fold@(d)
        in
            line
        end

fun follow_set{nD1,tD1:nat}(d: !DocOf(nD1, tD1), pending: bool): void =
    case+ d of
    | @DOC(s) => let
            val () = s.follow_caret := pending
        in
            fold@(d)
        end

implement doc_request_follow(d) = follow_set(d, true)

implement doc_drop_follow(d) = follow_set(d, false)

implement doc_take_follow(d) =
    case+ d of
    | @DOC(s) => let
            val pending = s.follow_caret
            val () = s.follow_caret := false
            prval () = fold@(d)
        in
            pending
        end

implement doc_visual_take(d) =
    case+ d of
    | @DOC(s) => let
            val rows = s.visual
            val () = s.visual := None_vt()
            prval () = fold@(d)
        in
            rows
        end

implement doc_visual_put(d, rows) =
    case+ d of
    | @DOC(s) => let
            val old = s.visual
            val () = s.visual := rows
            val () = visual_release(old)
            prval () = fold@(d)
        in
            ()
        end

implement doc_anchor_index_take(d) =
    case+ d of
    | @DOC(s) => let
            val index = s.anchors
            val () = s.anchors := buf_make(0)
            prval () = fold@(d)
        in
            index
        end

implement doc_anchor_index_put(d, index) =
    case+ d of
    | @DOC(s) => let
            val old = s.anchors
            val () = s.anchors := index
            val () = buf_free(old)
            prval () = fold@(d)
        in
            ()
        end

fun visual_current{b:bool}(slot: !option_vt(VisualRows, b), version: int): bool =
    case+ slot of
    | None_vt() => false
    | Some_vt(rows) => let
            val+ VisualRows(t, m, l, data, n, k, plans) = rows
        in
            ieq(k.version, version)
        end

implement doc_visual_active(d) =
    case+ d of
    | @DOC(s) => let
            val active = visual_current(s.visual, s.ver)
            prval () = fold@(d)
        in
            active
        end

fun visual_width{b:bool}(slot: !option_vt(VisualRows, b)): [w:nat] int(w) =
    case+ slot of
    | None_vt() => 0
    | Some_vt(rows) => let
            val+ VisualRows(t, m, l, data, n, key, plans) = rows
        in
            stored_nat("visual_width", key.width)
        end

implement doc_visual_width(d) =
    case+ d of
    | @DOC(s) => let
            val width = visual_width(s.visual)
            prval () = fold@(d)
        in
            width
        end

fun visual_count{b:bool}(slot: !option_vt(VisualRows, b), version: int, line: int): [c:nat] int(c) =
    case+ slot of
    | None_vt() => 0
    | Some_vt(rows) => let
            val+ VisualRows(t, m, l, data, n, k, plans) = rows
        in
            if ieq(k.version, version) then (
                case+ visual_rows_line_pending(rows, line) of
                | LineSettled() =>
                    (let
                        val @(ok, count) = visual_rows_count(rows, line)
                    in
                        if ok then
                            stored_nat("visual_row_count", count)
                        else
                            0
                    end)
                | LinePending() => 0
                | LineOutsideTable() =>
                    0 (* no rows known for a line outside the table: the same "no count" as a pending line *)
            ) else
                0
        end

implement doc_visual_line_rows(d, line) =
    case+ d of
    | @DOC(s) => let
            val count = visual_count(s.visual, s.ver, line)
            prval () = fold@(d)
        in
            count
        end

implement doc_visual_line_rows_upto(d, line, most) = let
    val count = doc_visual_line_rows(d, line)
in
    if count <= most then
        count
    else let
        val () = stored_rejected("beyond_line_bytes", "visual_row_count", count)
    in
        0
    end
end

implement doc_media_take(d) =
    case+ d of
    | @DOC(s) => let
            val index = s.media
            val () = s.media := buf_make(0)
            prval () = fold@(d)
        in
            index
        end

fun media_word_in{c,w:nat | 4 * w <= c}(
    index: !BufN(c),
    w: int(w),
    i: int
): @{found = bool, value = int} = let
    val k = airlock_int(i)
in
    if k >= 0 then (
        if k < w then
            @{found = true, value = bufn_get32(index, k)}
        else
            @{found = false, value = 0}
    ) else
        @{found = false, value = 0}
end

implement doc_media_words(d) =
    case+ d of
    | @DOC(s) => let
            val () = buf_index_var(s.media)
            val w = bufn_len(s.media) / 4
            val () = buf_unindex_var(s.media)
            prval () = fold@(d)
        in
            w
        end

implement doc_media_word(d, i) =
    case+ d of
    | @DOC(s) => let
            val () = buf_index_var(s.media)
            val w = bufn_len(s.media) / 4
            val r = media_word_in(s.media, w, i)
            val () = buf_unindex_var(s.media)
            prval () = fold@(d)
        in
            r
        end

implement doc_media_put(d, index) =
    case+ d of
    | @DOC(s) => let
            val old = s.media
            val () = s.media := index
            val () = buf_free(old)
            prval () = fold@(d)
        in
            ()
        end
