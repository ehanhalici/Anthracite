staload "data_font/text/font_text_draw.sats"

fn bind_mathb_height{nD1,tD1:nat}{k:nat | k < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(k),
    lh: PxSumNat
):<1> void = let
    val span = mathb_slice_bounds(d, i)
    val mb = math_layout_measure(f, r, d, span, MathDisplay())
    val dh = max(doc_math_block_height(lh), mb.a + mb.d + MATH_BLOCK_VERTICAL_PADDING_PIXELS * 2)
    val () =
        if doc_node_extent_at(d, i) != llint_of_int(dh) then
            doc_bump_ver(d)
        else
            ()
in
    media_height_put(d, i, dh)
end

fn bind_one_kind{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    colw: PxNat,
    shown: !Buf
):<1> void =
    if is_kind(k, KImage) then
        bind_image_height(d, i, c, r, shown, colw)
    else if is_kind(k, KEmbed) then
        bind_embed_height(f, d, i, c, r, vault, shown, lh, colw)
    else if is_kind(k, KMathb) then
        bind_mathb_height(f, r, d, i, lh)
    else
        ()

(* The media is bound once the link's answers are all known (resolve_media_path). *)
fn media_in_view{nD1,tD1:nat}{k:nat | k < nD1}(d: !DocOf(nD1, tD1), i: int(k)):<1> bool = let
    val range = doc_view_range(d)
in
    ilt(doc_node_start_at(d, i), range.finish) andalso igt(doc_node_end_at(d, i), range.start)
end

fn bind_one{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    colw: PxNat
):<1> void =
    if not(media_in_view(d, i)) then
        ()
    else let
        val k = doc_node_kind_at(d, i)
    in
        if is_kind(k, KImage) orelse is_kind(k, KEmbed) then let
            var rel = buf_make(BIND_ONE_REL_INITIAL_BYTES)
            var full = buf_make(BIND_ONE_FULL_INITIAL_BYTES)
            var shown: Buf = buf_make(BIND_ONE_SHOWN_INITIAL_BYTES)
            val ready = resolve_media_path(d, i, vault, c, rel, full, shown)
            val () =
                if ready then
                    bind_one_kind(f, d, i, k, c, r, vault, lh, colw, shown)
                else
                    ()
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
fn media_index_append(index: &Buf >> _, node: Nat):<1> void = let
    val () = buf_index_var(index)
    val k = bufn_len(index) / WORD32_BYTES
    val () = bufn_reserve(index, 4 * k + 4)
    val () = bufn_set32(index, k, node)
    val () = bufn_set_len(index, 4 * k + 4)
in
    buf_unindex_var(index)
end

fn media_index_stamp(index: &Buf >> _, generation: Nat):<1> void = let
    val () = buf_index_var(index)
    val () = bufn_reserve(index, 4)
    val () = bufn_set32(index, 0, generation)
in
    buf_unindex_var(index)
end

fn media_index_current_in{c:nat}(index: !BufN(c), generation: Nat):<1> bool = let
    val [l:int] l = bufn_len(index)
in
    if l >= 4 then
        ieq(bufn_get32(index, 0), generation)
    else
        false
end

fn media_index_current(index: &Buf >> _, generation: Nat):<1> bool = let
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
):<1> void =
    if i >= nn then
        ()
    else let
        prval () = doc_bounds(d)
        val k = doc_node_kind_at(d, i)
        val () =
            if is_kind(k, KImage) orelse is_kind(k, KEmbed) orelse is_kind(k, KMathb) then
                media_index_append(index, i)
            else
                ()
    in
        media_index_fill(nn, d, index, i + 1)
    end

fn media_index_prepare{nD1,tD1:nat}(f: !Font, d: !DocOf(nD1, tD1), index: &Buf >> _):<1> void =
    if media_index_current(index, doc_parse_generation(d)) then
        ()
    else let
        val () = font_count(f, CountMediaIndexBuilds)
        val () = buf_extend(index, WORD32_BYTES)
        val () = media_index_fill(doc_node_count(d), d, index, 0)
    in
        media_index_stamp(index, doc_parse_generation(d))
    end

fn bind_media_node{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    cc: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    colw: PxNat,
    node: NodeIxRead(nD1)
):<1> void = let
    val previous = work_scope(cc)
    val () = (
        case+ node of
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

fun bind_media_index{nD1,tD1:nat}{c,w:nat | 4 * w <= c; w <= SZ_MAX}{i:nat | i <= w} .<w-i>. (
    f: !Font,
    d: !DocOf(nD1, tD1),
    cc: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    colw: PxNat,
    index: !BufN(c),
    i: int(i),
    w: int(w)
):<1> void =
    if i >= w then
        ()
    else let
        val node = node_ix(doc_node_count(d), bufn_get32(index, i))
        val () = bind_media_node(f, d, cc, r, vault, lh, colw, node)
    in
        bind_media_index(f, d, cc, r, vault, lh, colw, index, i + 1, w)
    end

(* A current index is read where it lies in the document (no take/put, no allocation per frame).
   The word read is w - left: the walk counts the words left down (measure left). *)
fun bind_media_read{nD1,tD1:nat}{l,w:nat | l <= w} .<l>. (
    f: !Font,
    d: !DocOf(nD1, tD1),
    cc: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    colw: PxNat,
    left: int(l),
    w: int(w)
):<1> void =
    if left = 0 then
        ()
    else let
        val word = doc_media_word(d, w - left)
        val () =
            if word.found then let
                val node = node_ix(doc_node_count(d), word.value)
            in
                bind_media_node(f, d, cc, r, vault, lh, colw, node)
            end else
                ()
    in
        bind_media_read(f, d, cc, r, vault, lh, colw, left - 1, w)
    end

fn media_current{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> bool = let
    val head = doc_media_word(d, 0)
in
    head.found andalso ieq(head.value, doc_parse_generation(d))
end

fn bind_media_all{nD1,tD1:nat}{c:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    cc: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    colw: PxNat,
    index: !BufN(c)
):<1> void = let
    val w = bufn_len(index) / 4
in
    if w >= 1 then
        bind_media_index(f, d, cc, r, vault, lh, colw, index, 1, w)
    else
        ()
end

fn bind_media_rebuilt{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    colw: PxNat
):<1> void = let
    var index = doc_media_take(d)
    val () = media_index_prepare(f, d, index)
    val () = buf_index_var(index)
    val () = bind_media_all(f, d, c, r, vault, lh, colw, index)
    val () = buf_unindex_var(index)
    val () = media_index_stamp(index, doc_parse_generation(d))
in
    doc_media_put(d, index)
end

fn bind_media{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    colw: PxNat
):<1> void =
    if media_current(d) then let
        val w = doc_media_words(d)
    in
        if w >= 1 then
            bind_media_read(f, d, c, r, vault, lh, colw, w - 1, w)
        else
            ()
    end else
        bind_media_rebuilt(f, d, c, r, vault, lh, colw)

(* Top-level documents drawn in a viewport shape only the visible band now and
   the rest in background frames. Embedded documents stay exact: their height
   feeds the parent layout and their cached views. *)
fn deferred_wrap{nD1,tD1:nat}(d: !DocOf(nD1, tD1), c: !Cache):<1> bool = let
    val scope = work_scope(c)
in
    scope.active
        andalso scope.document = doc_identity(d)
        andalso ieq(doc_embed_level(d), 0)
        andalso igt(doc_text_len(d), VISUAL_DEFER_MIN_BYTES)
end

fn scope_viewport(c: !Cache):<> VisualViewport = let
    val scope = work_scope(c)
in
    @{anchorLine = scope.anchorLine, offset = scope.scroll, height = scope.height}
end

fn prepare_layout_geometry{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    c: !Cache,
    lh: PxSumNat,
    colw: PxNat,
    viewmode: ViewMode
):<1> DocPx =
    if deferred_wrap(d, c) then
        visual_layout_prepare_band(f, r, d, colw, viewmode, lh, scope_viewport(c))
    else let
        val () = visual_layout_prepare(f, r, d, colw, viewmode)
        val is_read = (if is_view_read(viewmode) then On else Off)
    in
        doc_layout_clocked(f, d, lh, is_read, colw)
    end

fn seed_media_node{nD1,tD1:nat}(d: !DocOf(nD1, tD1), node: NodeIxRead(nD1), lh: PxSumNat):<1> void =
    case+ node of
    | @{found = false, at = _} => ()
    | @{found = true, at = nx} => let
            val k = doc_node_kind_at(d, nx)
            val estimate = (
                if is_kind(k, KEmbed) then
                    lh * EMBED_ESTIMATED_LINES + EMBED_FRAME_PADDING_PIXELS
                else if is_kind(k, KMathb) then
                    doc_math_block_height(lh)
                else
                    lh * EMBED_ESTIMATED_LINES
            ): [h:nat | h <= I32_MAX] int(h)
        in
            if media_in_view(d, nx)
                andalso not(is_on(doc_node_hidden_at(d, nx)))
                andalso doc_node_extent_at(d, nx) <= 0LL
            then (
                media_height_put(d, nx, estimate);
                doc_bump_ver(d)
            ) else
                ()
        end

fun seed_media_index{nD1,tD1:nat}{c,w:nat | 4 * w <= c; w <= SZ_MAX}{i:nat | i <= w} .<w-i>. (
    d: !DocOf(nD1, tD1),
    index: !BufN(c),
    i: int(i),
    w: int(w),
    lh: PxSumNat
):<1> void =
    if i >= w then
        ()
    else let
        val () = seed_media_node(d, node_ix(doc_node_count(d), bufn_get32(index, i)), lh)
    in
        seed_media_index(d, index, i + 1, w, lh)
    end

(* The word read is w - left: the walk counts the words left down (measure left). *)
fun seed_media_read{nD1,tD1:nat}{l,w:nat | l <= w} .<l>. (
    d: !DocOf(nD1, tD1),
    left: int(l),
    w: int(w),
    lh: PxSumNat
):<1> void =
    if left = 0 then
        ()
    else let
        val word = doc_media_word(d, w - left)
        val () =
            if word.found then
                seed_media_node(d, node_ix(doc_node_count(d), word.value), lh)
            else
                ()
    in
        seed_media_read(d, left - 1, w, lh)
    end

fn seed_media_all{nD1,tD1:nat}{c:nat}(
    d: !DocOf(nD1, tD1),
    index: !BufN(c),
    lh: PxSumNat
):<1> void = let
    val w = bufn_len(index) / 4
in
    if w >= 1 then
        seed_media_index(d, index, 1, w, lh)
    else
        ()
end

fn seed_media_rebuilt{nD1,tD1:nat}(f: !Font, d: !DocOf(nD1, tD1), lh: PxSumNat):<1> void = let
    var index = doc_media_take(d)
    val () = media_index_prepare(f, d, index)
    val () = buf_index_var(index)
    val () = seed_media_all(d, index, lh)
    val () = buf_unindex_var(index)
in
    doc_media_put(d, index)
end

fn seed_media{nD1,tD1:nat}(f: !Font, d: !DocOf(nD1, tD1), lh: PxSumNat):<1> void =
    if media_current(d) then let
        val w = doc_media_words(d)
    in
        if w >= 1 then
            seed_media_read(d, w - 1, w, lh)
        else
            ()
    end else
        seed_media_rebuilt(f, d, lh)

(* Convergence loops (layout stabilises when no media height changes). A pass
   binds the media in view and re-lays out; the loop ends when the layout version
   no longer moves. Media heights settle within a few passes, so each loop is
   bounded by a budget of MEDIA_CONVERGENCE_PASSES passes (the static metric n of the recursion).
   Running out of passes is an explicit result: the pair is (height, converged)
   and prepare_scheduled turns "not converged" into a pending-work mark, so the
   next frame continues the layout instead of silently keeping the last height. *)
#define MEDIA_CONVERGENCE_PASSES 16
fun prepare_visible{nD1,tD1:nat}{n:nat} .<n>. (
    passes: Budget(n),
    f: !Font,
    d: !DocOf(nD1, tD1),
    cache: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    width: PxNat,
    mode: ViewMode
):<1> @(DocPx, bool) =
    if budget_left(passes) = 0 then
        @(prepare_layout_geometry(f, r, d, cache, lh, width, mode), false)
    else let
        val version = doc_layout_version(d)
        val () = bind_media(f, d, cache, r, vault, lh, width)
        val height = prepare_layout_geometry(f, r, d, cache, lh, width, mode)
    in
        if ieq(version, doc_layout_version(d)) then
            @(height, true)
        else
            prepare_visible(budget_spend(passes), f, d, cache, r, vault, lh, width, mode)
    end

fun prepare_nearby{nD2,tD2:nat}{n:nat} .<n>. (
    passes: Budget(n),
    f: !Font,
    d: !DocOf(nD2, tD2),
    cache: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    width: PxNat,
    mode: ViewMode
):<1> @(DocPx, bool) =
    if budget_left(passes) = 0 then
        @(prepare_layout_geometry(f, r, d, cache, lh, width, mode), false)
    else let
        val previous = work_scope(cache)
        val version = doc_layout_version(d)
        val @(visible, c1) = prepare_visible(
            budget_make(MEDIA_CONVERGENCE_PASSES),
            f,
            d,
            cache,
            r,
            vault,
            lh,
            width,
            mode
        )
        var overscan: EmbedWorkScope = previous
        val () = overscan.band := EmbedWorkOverscan()
        val () = work_set_scope(cache, overscan)
        val () = bind_media(f, d, cache, r, vault, lh, width)
        val background = prepare_layout_geometry(f, r, d, cache, lh, width, mode)
        val () = work_set_scope(cache, previous)
        val @(height, c2) = prepare_visible(
            budget_make(MEDIA_CONVERGENCE_PASSES),
            f,
            d,
            cache,
            r,
            vault,
            lh,
            width,
            mode
        )
    in
        if ieq(version, doc_layout_version(d)) orelse cache_work_pending(cache) then
            @(height, c1 andalso c2)
        else
            prepare_nearby(budget_spend(passes), f, d, cache, r, vault, lh, width, mode)
    end

fn prepare_scheduled{nD3,tD3:nat}(
    f: !Font,
    d: !DocOf(nD3, tD3),
    cache: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    width: PxNat,
    mode: ViewMode
):<1> DocPx = let
    val () = seed_media(f, d, lh)
    val initial = prepare_layout_geometry(f, r, d, cache, lh, width, mode)
    val @(height, converged) = prepare_nearby(
        budget_make(MEDIA_CONVERGENCE_PASSES),
        f,
        d,
        cache,
        r,
        vault,
        lh,
        width,
        mode
    )
    val () = if converged then () else work_mark_pending(cache)
in
    height
end

fn prepare_document_layout_now{nD4,tD4:nat}(
    f: !Font,
    d: !DocOf(nD4, tD4),
    cache: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    width: PxNat,
    mode: ViewMode
):<1> DocPx = let
    val scope = work_scope(cache)
in
    if scope.active andalso scope.document = doc_identity(d) then
        prepare_scheduled(f, d, cache, r, vault, lh, width, mode)
    else let
        val () = bind_media(f, d, cache, r, vault, lh, width)
    in
        prepare_layout_geometry(f, r, d, cache, lh, width, mode)
    end
end

implement prepare_document_layout(f, d, cache, r, vault, lh, width, mode) =
    if not(deferred_wrap(d, cache)) then
        prepare_document_layout_now(f, d, cache, r, vault, lh, width, mode)
    else let
        val shaped = visual_layout_background(
            f,
            r,
            d,
            width,
            mode,
            scope_viewport(cache),
            work_lines_left(cache)
        )
        val () = work_spend_lines(cache, shaped)
        val height = prepare_document_layout_now(f, d, cache, r, vault, lh, width, mode)
        val () =
            if igt(visual_layout_pending(d), 0) then
                work_mark_pending(cache)
            else
                ()
    in
        height
    end

(* Bold emphasis: a deep, saturated blue (0x3370F0), darker and stronger than the italic
   (0x4E86E4) and the link (0x5B92EC) yet legible on the dark background. *)
macdef COL_BOLD = col_rgba(0x33, 0x70, 0xF0, 0xFF)

(* Bold link text: the darkest, strongest blue (0x2A5CE6); its underline keeps the link blue. *)
macdef COL_BOLD_LINK = col_rgba(0x2A, 0x5C, 0xE6, 0xFF)

fn kind_col(k: NodeKind):<1> uint =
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

(* The middle of [l, h]: l + (h - l) / 2 lies in it (and below h when l < h). *)
fn bsearch_mid{l:nat}{h:int | l <= h; h <= SZ_MAX}(
    l: int(l),
    h: int(h)
):<> [m:int | l <= m; m <= h] int(m) = l + half(h - l)

fn bsearch_mid_lt{l:nat}{h:int | l < h; h <= SZ_MAX}(
    l: int(l),
    h: int(h)
):<> [m:int | l <= m; m < h] int(m) = l + half(h - l)

(* The last line at or above docy among [lo, hi], or best: at most hi, or best itself. *)
fun line_y_bsearch_m
    {nD1,tD1:nat}
    {v:int}
    {l,h,b:int | l >= 0; b >= 0; l <= h + 1; h <= SZ_MAX}
    .<h-l+1>.
(
    d: !DocOf(nD1, tD1),
    docy: llint(v),
    lo: int(l),
    hi: int(h),
    best: int(b)
):<1> [r:nat | r <= h || r == b] int(r) =
    if lo > hi then
        best
    else let
        val mid = bsearch_mid(lo, hi)
    in
        if doc_line_top(d, mid) <= docy then
            line_y_bsearch_m(d, docy, mid + 1, hi, mid)
        else
            line_y_bsearch_m(d, docy, lo, mid - 1, best)
    end
