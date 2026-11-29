staload "data_font/text/font_text_draw.sats"

fun bind_mathb_height{nD1,tD1:nat}{k:nat | k < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(k),
    lh: int
): void = let
    val @(st, en) = mathb_slice_bounds(d, i)
    val mb = math_layout_measure(f, r, d, st, en, 1)
    val dh = imax(
        doc_math_block_height(lh),
        iadd(iadd(mb.a, mb.d), imul(MATH_BLOCK_VERTICAL_PADDING_PIXELS, 2))
    )
    val old_h = doc_node_height_at(d, i)
    val () = if ine(old_h, dh) then doc_bump_ver(d) else ()
in
    doc_set_at(d, i, NF_HEIGHT, dh);
    doc_set_at(d, i, NF_AUX, dh)
end

fun bind_one_kind{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: int,
    colw: int,
    shown: !Buf
): void =
    if is_kind(k, KImage) then
        bind_image_height(d, i, c, r, shown, colw)
    else if is_kind(k, KEmbed) then
        bind_embed_height(f, d, i, c, r, vault, shown, lh, colw)
    else if is_kind(k, KMathb) then
        bind_mathb_height(f, r, d, i, lh)
    else
        ()

(* The media is bound once the link's answers are all known (resolve_media_path). *)
fun bind_one_kind_when{nD1,tD1:nat}{ix:nat | ix < nD1}(
    ready: bool,
    f: !Font,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: int,
    colw: int,
    shown: !Buf
): void =
    if ready then
        bind_one_kind(f, d, i, k, c, r, vault, lh, colw, shown)
    else
        ()

fun media_in_view{nD1,tD1:nat}{k:nat | k < nD1}(d: !DocOf(nD1, tD1), i: int(k)): bool = let
    val range = doc_view_range(d)
in
    ilt(doc_node_start_at(d, i), range.finish) andalso igt(doc_node_end_at(d, i), range.start)
end

fun bind_one{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: int,
    colw: int
): void =
    if not(media_in_view(d, i)) then
        ()
    else let
        val k = doc_node_kind_at(d, i)
    in
        if is_kind(k, KImage) orelse is_kind(k, KEmbed) then let
            var rel = buf_make(BIND_ONE_REL_INITIAL_BYTES)
            var full = buf_make(BIND_ONE_FULL_INITIAL_BYTES)
            var shown = buf_make(BIND_ONE_SHOWN_INITIAL_BYTES)
            val ready = resolve_media_path(d, i, vault, c, rel, full, shown)
            val () = bind_one_kind_when(ready, f, d, i, k, c, r, vault, lh, colw, shown)
            val () = buf_free(rel)
            val () = buf_free(full)
        in
            buf_free(shown)
        end else if is_kind(k, KMathb) then let
            var dummy = buf_make(BIND_ONE_DUMMY_INITIAL_BYTES)
            val () = bind_one_kind(f, d, i, k, c, r, vault, lh, colw, dummy)
        in
            buf_free(dummy)
        end else
            ()
    end

(* The media index is word 0 (the parse generation it was built for) followed by
   one node word per image/embed/math block. bufn_len is a static index bounded
   by the capacity, so the word loops below are proven. *)
fun media_index_append(index: &Buf >> _, node: int): void = let
    val () = buf_index_var(index)
    val k = bufn_len(index) / WORD32_BYTES
    val () = bufn_reserve(index, 4 * k + 4)
    val () = bufn_set32(index, k, node)
    val () = bufn_set_len(index, 4 * k + 4)
in
    buf_unindex_var(index)
end

fun media_index_stamp(index: &Buf >> _, generation: int): void = let
    val () = buf_index_var(index)
    val () = bufn_reserve(index, 4)
    val () = bufn_set32(index, 0, generation)
in
    buf_unindex_var(index)
end

fun media_index_current_in{c:nat}(index: !BufN(c), generation: int): bool = let
    val [l:int] l = bufn_len(index)
in
    if l >= 4 then
        ieq(bufn_get32(index, 0), generation)
    else
        false
end

fun media_index_current(index: &Buf >> _, generation: int): bool = let
    val () = buf_index_var(index)
    val r = media_index_current_in(index, generation)
    val () = buf_unindex_var(index)
in
    r
end

fun media_index_fill{nD1,tD1:nat}{i:nat | i <= nD1} .<nD1-i>. (
    nn: int(nD1),
    d: !DocOf(nD1, tD1),
    index: &Buf >> _,
    i: int(i)
): void =
    if i >= nn then
        ()
    else let
        val k = doc_node_kind_at(d, i)
        val () =
            if is_kind(k, KImage) orelse is_kind(k, KEmbed) orelse is_kind(k, KMathb) then
                media_index_append(index, i)
            else
                ()
    in
        media_index_fill(nn, d, index, i + 1)
    end

fun media_index_prepare{nD1,tD1:nat}(d: !DocOf(nD1, tD1), index: &Buf >> _): void =
    if media_index_current(index, doc_parse_generation(d)) then
        ()
    else let
        val () = performance_note(PERF_MEDIA_INDEX_BUILDS, 1)
        val () = buf_extend(index, WORD32_BYTES)
        val () = media_index_fill(doc_node_count(d), d, index, 0)
    in
        media_index_stamp(index, doc_parse_generation(d))
    end

fun bind_media_node{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    cc: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: int,
    colw: int,
    node: int
): void = let
    val previous = work_scope(cc)
    val () = (
        case+ node_ix(doc_node_count(d), node) of
        | @{found = false, at = _} => ()
        | @{found = true, at = nx} =>
            if work_in_band(d, nx, cc) andalso not(is_on(doc_node_hidden_at(d, nx))) then let
                val () = work_focus(d, nx, cc)
            in
                bind_one(f, d, nx, cc, r, vault, lh, colw)
            end else
                ()
    )
in
    work_set_scope(cc, previous)
end

fun bind_media_index{nD1,tD1:nat}{c,w:nat | 4 * w <= c}{i:nat | i <= w} .<w-i>. (
    f: !Font,
    d: !DocOf(nD1, tD1),
    cc: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: int,
    colw: int,
    index: !BufN(c),
    i: int(i),
    w: int(w)
): void =
    if i >= w then
        ()
    else let
        val () = bind_media_node(f, d, cc, r, vault, lh, colw, bufn_get32(index, i))
    in
        bind_media_index(f, d, cc, r, vault, lh, colw, index, i + 1, w)
    end

(* A current index is read where it lies in the document (no take/put, no allocation per frame). *)
fun bind_media_read{nD1,tD1:nat}{i,w:nat | i <= w} .<w-i>. (
    f: !Font,
    d: !DocOf(nD1, tD1),
    cc: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: int,
    colw: int,
    i: int(i),
    w: int(w)
): void =
    if i >= w then
        ()
    else let
        val word = doc_media_word(d, i)
        val () =
            if word.found then
                bind_media_node(f, d, cc, r, vault, lh, colw, word.value)
            else
                ()
    in
        bind_media_read(f, d, cc, r, vault, lh, colw, i + 1, w)
    end

fun media_current{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): bool = let
    val head = doc_media_word(d, 0)
in
    head.found andalso ieq(head.value, doc_parse_generation(d))
end

fun bind_media_all{nD1,tD1:nat}{c:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    cc: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: int,
    colw: int,
    index: !BufN(c)
): void = let
    val w = bufn_len(index) / 4
in
    if w >= 1 then
        bind_media_index(f, d, cc, r, vault, lh, colw, index, 1, w)
    else
        ()
end

fun bind_media_rebuilt{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: int,
    colw: int
): void = let
    var index = doc_media_take(d)
    val () = media_index_prepare(d, index)
    val () = buf_index_var(index)
    val () = bind_media_all(f, d, c, r, vault, lh, colw, index)
    val () = buf_unindex_var(index)
    val () = media_index_stamp(index, doc_parse_generation(d))
in
    doc_media_put(d, index)
end

fun bind_media{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: int,
    colw: int,
    i: int
): void =
    if media_current(d) then let
        val w = doc_media_words(d)
    in
        if w >= 1 then
            bind_media_read(f, d, c, r, vault, lh, colw, 1, w)
        else
            ()
    end else
        bind_media_rebuilt(f, d, c, r, vault, lh, colw)

(* Top-level documents drawn in a viewport shape only the visible band now and
   the rest in background frames. Embedded documents stay exact: their height
   feeds the parent layout and their cached views. *)
fun deferred_wrap{nD1,tD1:nat}(d: !DocOf(nD1, tD1), c: !Cache): bool = let
    val scope = work_scope(c)
in
    scope.active
        andalso scope.document = doc_identity(d)
        andalso ieq(doc_embed_level(d), 0)
        andalso igt(doc_text_len(d), VISUAL_DEFER_MIN_BYTES)
end

fun scope_viewport(c: !Cache): VisualViewport = let
    val scope = work_scope(c)
in
    @{anchorLine = scope.anchorLine, offset = scope.scroll, height = scope.height}
end

fun prepare_layout_geometry{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    c: !Cache,
    lh: int,
    colw: int,
    viewmode: ViewMode
): [h:nat] int(h) =
    if deferred_wrap(d, c) then
        visual_layout_prepare_band(f, r, d, colw, viewmode, lh, scope_viewport(c))
    else let
        val () = visual_layout_prepare(f, r, d, colw, viewmode)
        val is_read = (if is_view_read(viewmode) then 1 else 0)
    in
        doc_layout_clocked(rend_clock(r), d, lh, is_read, colw)
    end

fun seed_media_node{nD1,tD1:nat}(d: !DocOf(nD1, tD1), node: int, lh: int): void =
    case+ node_ix(doc_node_count(d), node) of
    | @{found = false, at = _} => ()
    | @{found = true, at = nx} => let
            val k = doc_node_kind_at(d, nx)
            val estimate =
                if is_kind(k, KEmbed) then
                    iadd(imul(lh, EMBED_ESTIMATED_LINES), EMBED_FRAME_PADDING_PIXELS)
                else if is_kind(k, KMathb) then
                    doc_math_block_height(lh)
                else
                    imul(lh, EMBED_ESTIMATED_LINES)
        in
            if media_in_view(d, nx)
                andalso not(is_on(doc_node_hidden_at(d, nx)))
                andalso ile(doc_node_height_at(d, nx), 0)
            then (
                doc_set_at(d, nx, NF_HEIGHT, estimate);
                doc_set_at(d, nx, NF_AUX, estimate);
                doc_bump_ver(d)
            ) else
                ()
        end

fun seed_media_index{nD1,tD1:nat}{c,w:nat | 4 * w <= c}{i:nat | i <= w} .<w-i>. (
    d: !DocOf(nD1, tD1),
    index: !BufN(c),
    i: int(i),
    w: int(w),
    lh: int
): void =
    if i >= w then
        ()
    else let
        val () = seed_media_node(d, bufn_get32(index, i), lh)
    in
        seed_media_index(d, index, i + 1, w, lh)
    end

fun seed_media_read{nD1,tD1:nat}{i,w:nat | i <= w} .<w-i>. (
    d: !DocOf(nD1, tD1),
    i: int(i),
    w: int(w),
    lh: int
): void =
    if i >= w then
        ()
    else let
        val word = doc_media_word(d, i)
        val () =
            if word.found then
                seed_media_node(d, word.value, lh)
            else
                ()
    in
        seed_media_read(d, i + 1, w, lh)
    end

fun seed_media_all{nD1,tD1:nat}{c:nat}(d: !DocOf(nD1, tD1), index: !BufN(c), lh: int): void = let
    val w = bufn_len(index) / 4
in
    if w >= 1 then
        seed_media_index(d, index, 1, w, lh)
    else
        ()
end

fun seed_media_rebuilt{nD1,tD1:nat}(d: !DocOf(nD1, tD1), lh: int): void = let
    var index = doc_media_take(d)
    val () = media_index_prepare(d, index)
    val () = buf_index_var(index)
    val () = seed_media_all(d, index, lh)
    val () = buf_unindex_var(index)
in
    doc_media_put(d, index)
end

fun seed_media{nD1,tD1:nat}(d: !DocOf(nD1, tD1), lh: int): void =
    if media_current(d) then let
        val w = doc_media_words(d)
    in
        if w >= 1 then
            seed_media_read(d, 1, w, lh)
        else
            ()
    end else
        seed_media_rebuilt(d, lh)

(* Convergence loops (layout stabilises when no media height changes). A pass
   binds the media in view and re-lays out; the loop ends when the layout version
   no longer moves. Media heights settle within a few passes, so each loop is
   bounded by MEDIA_CONVERGENCE_PASSES (the static metric n of the recursion).
   Running out of passes is an explicit result: the pair is (height, converged)
   and prepare_scheduled turns "not converged" into a pending-work mark, so the
   next frame continues the layout instead of silently keeping the last height. *)
#define MEDIA_CONVERGENCE_PASSES 16
fun prepare_visible{nD1,tD1:nat}{n:nat} .<n>. (
    fuel: int(n),
    f: !Font,
    d: !DocOf(nD1, tD1),
    cache: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: int,
    width: int,
    mode: ViewMode
): @([h:nat] int(h), bool) =
    if fuel = 0 then
        @(prepare_layout_geometry(f, r, d, cache, lh, width, mode), false)
    else let
        val version = doc_layout_version(d)
        val () = bind_media(f, d, cache, r, vault, lh, width, 0)
        val height = prepare_layout_geometry(f, r, d, cache, lh, width, mode)
    in
        if ieq(version, doc_layout_version(d)) then
            @(height, true)
        else
            prepare_visible(fuel - 1, f, d, cache, r, vault, lh, width, mode)
    end

fun prepare_nearby{nD2,tD2:nat}{n:nat} .<n>. (
    fuel: int(n),
    f: !Font,
    d: !DocOf(nD2, tD2),
    cache: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: int,
    width: int,
    mode: ViewMode
): @([h:nat] int(h), bool) =
    if fuel = 0 then
        @(prepare_layout_geometry(f, r, d, cache, lh, width, mode), false)
    else let
        val previous = work_scope(cache)
        val version = doc_layout_version(d)
        val @(visible, c1) =
            prepare_visible(MEDIA_CONVERGENCE_PASSES, f, d, cache, r, vault, lh, width, mode)
        var overscan: EmbedWorkScope = previous
        val () = overscan.band := EmbedWorkOverscan()
        val () = work_set_scope(cache, overscan)
        val () = bind_media(f, d, cache, r, vault, lh, width, 0)
        val background = prepare_layout_geometry(f, r, d, cache, lh, width, mode)
        val () = work_set_scope(cache, previous)
        val @(height, c2) =
            prepare_visible(MEDIA_CONVERGENCE_PASSES, f, d, cache, r, vault, lh, width, mode)
    in
        if ieq(version, doc_layout_version(d)) orelse cache_work_pending(cache) then
            @(height, c1 andalso c2)
        else
            prepare_nearby(fuel - 1, f, d, cache, r, vault, lh, width, mode)
    end

fun prepare_scheduled{nD3,tD3:nat}(
    f: !Font,
    d: !DocOf(nD3, tD3),
    cache: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: int,
    width: int,
    mode: ViewMode
): [h:nat] int(h) = let
    val () = seed_media(d, lh)
    val initial = prepare_layout_geometry(f, r, d, cache, lh, width, mode)
    val @(height, converged) =
        prepare_nearby(MEDIA_CONVERGENCE_PASSES, f, d, cache, r, vault, lh, width, mode)
    val () = if converged then () else work_mark_pending(cache)
in
    height
end

fun prepare_document_layout_now{nD4,tD4:nat}(
    f: !Font,
    d: !DocOf(nD4, tD4),
    cache: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: int,
    width: int,
    mode: ViewMode
): [h:nat] int(h) = let
    val scope = work_scope(cache)
in
    if scope.active andalso scope.document = doc_identity(d) then
        prepare_scheduled(f, d, cache, r, vault, lh, width, mode)
    else let
        val () = bind_media(f, d, cache, r, vault, lh, width, 0)
    in
        prepare_layout_geometry(f, r, d, cache, lh, width, mode)
    end
end

implement prepare_document_layout(f, d, cache, r, vault, lh, width, mode) =
    if not(deferred_wrap(d, cache)) then
        prepare_document_layout_now(f, d, cache, r, vault, lh, width, mode)
    else let
        val () = visual_layout_background(
            f,
            r,
            d,
            width,
            mode,
            scope_viewport(cache),
            work_clock(cache),
            VISUAL_WRAP_BACKGROUND_BUDGET_NS
        )
        val height = prepare_document_layout_now(f, d, cache, r, vault, lh, width, mode)
        val () =
            if igt(visual_layout_pending(d), 0) then
                work_mark_pending(cache)
            else
                ()
    in
        height
    end

(* Bold emphasis: a warm amber (0xE5B567), apart from the blue italic and link and the light grey body. *)
macdef COL_BOLD = col_rgba(0xE5, 0xB5, 0x67, 0xFF)

fun kind_col(k: NodeKind): uint =
    if is_heading(k) then
        col_heading()
    else if is_kind(k, KWiki) orelse is_kind(k, KEmbed) orelse is_kind(k, KLink) then
        col_link()
    else if is_kind(k, KTag) then
        col_tag()
    else if is_kind(k, KHigh) then
        col_hightxt()
    else if is_kind(k, KBold) then
        COL_BOLD
    else if is_kind(k, KItalic) then
        col_task()
    else if is_kind(k, KStrike) then
        col_muted()
    else if is_kind(k, KMath) orelse is_kind(k, KMathb) then
        col_math()
    else if is_kind(k, KCode) then
        col_code()
    else if is_kind(k, KQuote) then
        col_quote()
    else if is_kind(k, KTask) then
        col_task()
    else if is_kind(k, KFm) then
        col_fm()
    else if is_kind(k, KFn) orelse is_kind(k, KFndef) then
        col_task()
    else
        col_text()

fun is_box(k: NodeKind): bool =
    is_kind(k, KPara)
        orelse is_heading(k)
        orelse is_kind(k, KLi)
        orelse is_kind(k, KQuote)
        orelse is_kind(k, KCode)
        orelse is_kind(k, KTable)
        orelse is_kind(k, KTask)
        orelse is_kind(k, KFndef)
        orelse is_kind(k, KFm)

fun text_end_m{nD5,tD5:nat}{j,e:int | j <= e} .<e-j>. (
    d: !DocOf(nD5, tD5),
    j: int(j),
    b: int(e)
): int =
    if j < b then (
        if not(doc_byte_is(d, j, CHAR_LF)) then
            text_end_m(d, j + 1, b)
        else
            j
    ) else
        j

fun text_run_end{nD6,tD6:nat}(d: !DocOf(nD6, tD6), i0: int, b: int): int = let
    val sj = airlock_int(i0)
    val se = airlock_int(b)
in
    if sj <= se then text_end_m(d, sj, se) else i0
end

fun draw_bytes_prefix_width{nD7,tD7:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD7, tD7),
    a: int,
    scratch: &Buf >> _
): int = let
    val line0 = doc_line_of(d, a)
    val ls0 = doc_line_start(d, line0)
    val scap = buf_cap(scratch)
    val n_pre =
        if igt(a, ls0) then
            doc_slice_buf(d, ls0, a, scratch, scap)
        else
            0
in
    if igt(n_pre, 0) then
        font_width_buf(f, r, scratch, n_pre)
    else
        0
end

fun draw_bytes_run{nD8,tD8:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD8, tD8),
    i0: int,
    j: int,
    x0: int,
    oy: int,
    scroll: int,
    c: uint,
    scratch: &Buf >> _
): int = let
    val scap = buf_cap(scratch)
    val n = doc_slice_buf(d, i0, j, scratch, scap)
    val y0 = isub(iadd(oy, doc_line_y(d, doc_line_of(d, i0))), scroll)
in
    font_draw_buf(f, r, x0, y0, scratch, n, c)
end

fun draw_bytes_m{nD9,tD9:nat}{i,e:int | i <= e} .<e-i>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(nD9, tD9),
    i0: int(i),
    b: int(e),
    x: int,
    x0: int,
    oy: int,
    scroll: int,
    c: uint,
    scratch: &Buf >> _
): void =
    if i0 < b then
        if doc_byte_is(d, i0, CHAR_LF) then
            draw_bytes_m(f, r, d, i0 + 1, b, x, x, oy, scroll, c, scratch)
        else let
            val j = text_run_end(d, i0, b)
            val adv = draw_bytes_run(f, r, d, i0, j, x0, oy, scroll, c, scratch)
        in
            draw_bytes_m(
                f,
                r,
                d,
                cursor_next(i0, b, j),
                b,
                x,
                iadd(x0, adv),
                oy,
                scroll,
                c,
                scratch
            )
        end
    else
        ()

fun draw_bytes{nD10,tD10:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD10, tD10),
    a: int,
    b: int,
    x: int,
    oy: int,
    scroll: int,
    c: uint,
    scratch: &Buf >> _
): void = let
    val line0 = doc_line_of(d, a)
    val x0 = line_base_pos(f, r, d, line0, x, scratch)
    val pre_w = draw_bytes_prefix_width(f, r, d, a, scratch)
    val sa = airlock_int(a)
    val sb = airlock_int(b)
in
    if sa <= sb then
        draw_bytes_m(f, r, d, sa, sb, x0, iadd(x0, pre_w), oy, scroll, c, scratch)
    else
        ()
end

fun bsearch_mid{l,h:int | l <= h}(l: int(l), h: int(h)): [m:int | l <= m; m <= h] int(m) = let
    val sm = airlock_int(iadd(l, idiv(isub(h, l), 2)))
in
    if sm < l then l else if sm > h then h else sm
end

fun bsearch_mid_lt{l,h:int | l < h}(l: int(l), h: int(h)): [m:int | l <= m; m < h] int(m) = let
    val sm = airlock_int(iadd(l, idiv(isub(h, l), 2)))
in
    if sm < l then
        l
    else if sm >= h then
        h - 1
    else
        sm
end

fun line_y_bsearch_m{nD1,tD1:nat}{l,h,b:int | l >= 0; b >= 0; l <= h + 1} .<h-l+1>. (
    d: !DocOf(nD1, tD1),
    docy: int,
    lo: int(l),
    hi: int(h),
    best: int(b)
): [r:nat] int(r) =
    if lo > hi then
        best
    else let
        val mid = bsearch_mid(lo, hi)
        val ly = doc_line_y(d, mid)
    in
        if ile(ly, docy) then
            line_y_bsearch_m(d, docy, mid + 1, hi, mid)
        else
            line_y_bsearch_m(d, docy, lo, mid - 1, best)
    end
