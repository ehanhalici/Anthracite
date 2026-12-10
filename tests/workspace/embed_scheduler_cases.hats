staload "os/fs_buf.sats"

fun scheduler_pages{n:nat} .<n>. (
    left: int(n),
    root: !Buf,
    index: int,
    remove: bool,
    contents: string,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else let
        val path = depth_path(root, index)
        val result =
            if remove then
                fs_unlink(buf_cstr(path))
            else let
                val text = bytes(contents)
                val length = buf_len(text)
                val written = fs_write_buf(buf_cstr(path), text, length)
                val () = buf_free(text)
            in
                test_miss(ieq(written, 1))
            end
        val () = buf_free(path)
    in
        scheduler_pages(
            left - 1,
            root,
            iadd(index, 1),
            remove,
            contents,
            acc + test_miss(ieq(result, 0))
        )
    end

fun scheduler_frame{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    root: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    scroll: int
): void = let
    val () = rend_begin(r, 640, 480)
in
    test_draw_doc(f, r, d, 0, 36, 640, 120, scroll, font_line_h(f), root, cache, scratch, ViewRead)
end

fun scheduler_drain{nD1,tD1:nat}{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    root: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): bool =
    if left = 0 then
        false
    else let
        val () = cache_work_begin(cache, test_now(), cache_work_quota_default())
        val () = scheduler_frame(f, r, d, root, cache, scratch, 0)
    in
        if cache_work_pending(cache) then
            scheduler_drain(left - 1, f, r, d, root, cache, scratch)
        else
            true
    end

fun scheduler_anchor(
    f: !Font,
    r: !Rend,
    d: Doc,
    root: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): bool = let
    val changed = write_note(root, "depth-C.md", "a\nb\nc\nd\ne\nf\ng\nh\ni\nj\nk\nl\n")
    val () = buf_free(changed)
    val scroll = iadd(doc_line_y(d, 3), 1)
    val tabs = TCons(d, buf_make(0), buf_make(0), scroll, TNil())
    val () = cache_work_begin(cache, test_now(), cache_work_quota_default())
    val drawn = test_draw_focus(
        f,
        r,
        tabs,
        0,
        0,
        36,
        640,
        120,
        font_line_h(f),
        root,
        cache,
        scratch,
        0,
        ViewRead
    )
    val stable =
        case+ drawn of
        | TNil() => false
        | TCons(doc, p, t, sc, rest) => ieq(sc, iadd(doc_line_y(doc, 3), 1))
    val () = tabs_free(drawn)
in
    stable
end

fun hidden_embed_schedule(f: !Font, r: !Rend, root: !Buf): Nat = let
    val source = bytes("# folded\n![[depth-A]]\n")
    var d: Doc = doc_open()
    val length = buf_len(source)
    val () = doc_insert_buf(d, source, length)
    val () = buf_free(source)
    val node = doc_line_node_foldable(d, 0)
    val () = doc_toggle(d, node)
    var cache: Cache = CNil()
    var scratch: Buf = buf_make(256)
    val () = cache_work_begin(cache, test_now(), cache_work_quota_default())
    val () = scheduler_frame(f, r, d, root, cache, scratch, 0)
    val () = performance_enable(1)
    val () = performance_reset()
    val () = cache_work_begin(cache, test_now(), cache_work_quota_default())
    val () = scheduler_frame(f, r, d, root, cache, scratch, 0)
    val stable =
        performance_value(PERF_DOCUMENT_LOADS) = 0ULL
            andalso performance_value(PERF_WRAP_BUILDS) = 0ULL
            andalso performance_value(PERF_LAYOUT_BUILDS) = 0ULL
    val () = performance_enable(0)
    val () = cache_free(cache)
    val () = buf_free(scratch)
    val () = doc_free(d)
in
    test_miss(stable)
end

fun scheduled_view_exists{n:nat} .<n>. (
    left: int(n),
    cache: !Cache,
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
): bool =
    if left = 0 then
        false
    else
        case+ cache of
        | CNil() => false
        | CWork(s, pins, rest) => scheduled_view_exists(left - 1, rest, path, stamp, key)
        | CMemo(memo, rest) => scheduled_view_exists(left - 1, rest, path, stamp, key)
        | CSelection(s, p, rest) => scheduled_view_exists(left - 1, rest, path, stamp, key)
        | CCons(p, t, w, h, rest) => scheduled_view_exists(left - 1, rest, path, stamp, key)
        | CEmbed(p, s, d, w, h, rest) => scheduled_view_exists(left - 1, rest, path, stamp, key)
        | CView(p, s, state, rest) => let
                val matches =
                    case+ state of
                    | EmbedViewPending() => false
                    | EmbedViewReady(k, g) =>
                        buffer_equal_from(p, path, 0)
                            andalso embedded_source_equal(s, stamp)
                            andalso visual_key_context_matches(k, key)
            in
                matches orelse scheduled_view_exists(left - 1, rest, path, stamp, key)
            end

fun scheduled_pins_saved{n:nat} .<n>. (pins: !EmbedPins(n), cache: !Cache, count: &int >> _): bool =
    case+ pins of
    | EmbedPinsNil() => true
    | EmbedPinsCons(path, stamp, key, rest) => let
            val () = count := iadd(count, 1)
        in
            scheduled_view_exists(512, cache, path, stamp, key)
                andalso scheduled_pins_saved(rest, cache, count)
        end

fun copy_pins_into{n:nat} .<n>. (pins: !EmbedPins(n), dst: &EmbedPins(n)? >> EmbedPins(n)): void =
    case+ pins of
    | EmbedPinsNil() => dst := EmbedPinsNil()
    | EmbedPinsCons(path, stamp, key, rest) => let
            var copy: Buf = buf_make(buf_len(path))
            val () = buffer_append_range(copy, path, 0, buf_len(path))
            val () = dst := EmbedPinsCons{0}(copy, stamp, key, _)
            val+ EmbedPinsCons(_, _, _, tail) = dst
            val () = copy_pins_into(rest, tail)
            prval () = fold@(dst)
        in
            ()
        end

fun copy_scheduled_pins{n:nat}(pins: !EmbedPins(n)): EmbedPins(n) = let
    var copy: EmbedPins(n)?
    val () = copy_pins_into(pins, copy)
in
    copy
end

fun snapshot_scheduled_pins{n:nat} .<n>. (left: int(n), cache: !Cache): EmbedPinsAll =
    if left = 0 then
        EmbedPinsNil()
    else
        case+ cache of
        | CNil() => EmbedPinsNil()
        | CWork(s, pins, rest) => copy_scheduled_pins(pins)
        | CSelection(s, p, rest) => snapshot_scheduled_pins(left - 1, rest)
        | CMemo(memo, rest) => snapshot_scheduled_pins(left - 1, rest)
        | CCons(p, t, w, h, rest) => snapshot_scheduled_pins(left - 1, rest)
        | CEmbed(p, s, d, w, h, rest) => snapshot_scheduled_pins(left - 1, rest)
        | CView(p, s, state, rest) => snapshot_scheduled_pins(left - 1, rest)

fun release_scheduled_pins{n:nat} .<n>. (pins: EmbedPins(n)): void =
    case+ pins of
    | ~EmbedPinsNil() => ()
    | ~EmbedPinsCons(path, stamp, key, rest) => let
            val () = buf_free(path)
        in
            release_scheduled_pins(rest)
        end

fun all_scheduled_pins(cache: !Cache, count: &int >> _): bool = let
    val pins = snapshot_scheduled_pins(512, cache)
    val saved = scheduled_pins_saved(pins, cache, count)
    val () = release_scheduled_pins(pins)
in
    saved
end

fun scheduler_visible_pins{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    root: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): bool = let
    val () = cache_work_begin(cache, test_now(), cache_work_quota_default())
    val () = scheduler_frame(f, r, d, root, cache, scratch, 0)
    val () = populate_views(26, f, r, d, cache, root, 0)
    var count: int = 0
    val pinned = all_scheduled_pins(cache, count)
    val stats = cache_embed_stats(cache)
in
    pinned andalso igt(count, 0) andalso ieq(stats.views, 128) andalso stats.viewBytes <= 67108864LL
end

fun overscan_closure_frame{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    root: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): void = let
    val lh = font_document_line_height(f, font_line_h(f))
    val () = rend_begin(r, 640, 480)
in
    test_draw_doc(
        f,
        r,
        d,
        0,
        36,
        640,
        imul(iadd(lh, 8), 2),
        0,
        font_line_h(f),
        root,
        cache,
        scratch,
        ViewRead
    )
end

fun overscan_closure_case(f: !Font, r: !Rend, root: !Buf): Nat = let
    val created = scheduler_pages(5, root, 0, false, "short\n", 0)
    val source = bytes("![[depth-A]]\n![[depth-B]]\n![[depth-C]]\n![[depth-D]]\n![[depth-E]]\n")
    var d: Doc = doc_open()
    val length = buf_len(source)
    val () = doc_insert_buf(d, source, length)
    val () = buf_free(source)
    val scope: EmbedWorkScope = @{
        active = false,
        document = the_null_ptr,
        anchorLine = ~1,
        scroll = 0,
        height = 0,
        foreground = true,
        childDelta = 0,
        band = EmbedWorkVisible()
    }
    val state: EmbedWorkState = @{
        enabled = true,
        quota = @{embeds = 4096, lines = 4096},
        pending = false,
        scope = scope,
        now = test_now(),
        fit = @{to = ImageFitToColumn(), doc = the_null_ptr, most = 1, tallest = 0}
    }
    var cache: Cache = CWork(state, EmbedPinsNil(), CNil())
    var scratch: Buf = buf_make(256)
    val () = overscan_closure_frame(f, r, d, root, cache, scratch)
    val first = cache_embed_stats(cache)
    val height = doc_layout_cache_height(d)
    val ready = not(cache_work_pending(cache))
    val () = performance_enable(1)
    val () = performance_reset()
    val () = cache_work_begin(cache, test_now(), cache_work_quota_default())
    val () = overscan_closure_frame(f, r, d, root, cache, scratch)
    val warm =
        performance_value(PERF_DOCUMENT_LOADS) = 0ULL
            andalso performance_value(PERF_WRAP_BUILDS) = 0ULL
            andalso performance_value(PERF_LAYOUT_BUILDS) = 0ULL
    val after = cache_embed_stats(cache)
    val stable =
        ieq(height, doc_layout_cache_height(d)) andalso ieq(first.documents, after.documents)
    val () = performance_enable(0)
    val () = cache_free(cache)
    val () = buf_free(scratch)
    val () = doc_free(d)
    val removed = scheduler_pages(5, root, 0, true, "", 0)
    val () = println!(
        "event=overscan_closure ready=",
        ready,
        " warm=",
        warm,
        " stable=",
        stable,
        " documents=",
        first.documents
    )
in
    created
        + removed
        + test_miss(ready
            andalso warm
            andalso stable
            andalso igt(first.documents, 0)
            andalso ilt(first.documents, 5))
end

fun scheduler_fixture(f: !Font, r: !Rend, root: !Buf): Nat = let
    val closure = overscan_closure_case(f, r, root)
    val created =
        scheduler_pages(5, root, 0, false, "alpha\nbeta\ngamma\ndelta\nepsilon\nzeta\n", 0)
    val hidden = hidden_embed_schedule(f, r, root)
    val source = bytes("![[depth-A]]\n![[depth-B]]\n![[depth-C]]\n![[depth-D]]\n![[depth-E]]\n")
    var d: Doc = doc_open()
    val length = buf_len(source)
    val () = doc_insert_buf(d, source, length)
    val () = buf_free(source)
    val scope: EmbedWorkScope = @{
        active = false,
        document = the_null_ptr,
        anchorLine = ~1,
        scroll = 0,
        height = 0,
        foreground = true,
        childDelta = 0,
        band = EmbedWorkVisible()
    }
    val state: EmbedWorkState = @{
        enabled = true,
        quota = @{embeds = 0, lines = 64},
        pending = false,
        scope = scope,
        now = test_now(),
        fit = @{to = ImageFitToColumn(), doc = the_null_ptr, most = 1, tallest = 0}
    }
    var cache: Cache = CWork(state, EmbedPinsNil(), CNil())
    var scratch: Buf = buf_make(256)
    val () = scheduler_frame(f, r, d, root, cache, scratch, 0)
    val stats = cache_embed_stats(cache)
    val deferred =
        cache_work_pending(cache)
            andalso igt(stats.documents, 0)
            andalso ilt(stats.documents, 5)
            andalso ieq(stats.pending, 0)
    val drained = scheduler_drain(10, f, r, d, root, cache, scratch)
    val ready = cache_embed_stats(cache)
    val limited = ilt(ready.documents, 5)
    val () = cache_work_begin(cache, test_now(), cache_work_quota_default())
    val chh = doc_layout_cache_height(d)
    val top = isub(chh, 120)
    val tall = ige(top, 0)
    val () =
        if tall then
            ()
        else
            println!(
                "event=embed_scheduler status=rejected reason=document_shorter_than_scroll_target height=",
                chh
            )
    val () = scheduler_frame(f, r, d, root, cache, scratch, if tall then top else 0)
    val end_stats = cache_embed_stats(cache)
    val reached = igt(end_stats.documents, ready.documents)
    val pinned = scheduler_visible_pins(f, r, d, root, cache, scratch)
    val stable = scheduler_anchor(f, r, d, root, cache, scratch)
    val () = cache_free(cache)
    val () = buf_free(scratch)
    val removed = scheduler_pages(5, root, 0, true, "", 0)
    val () = println!(
        "event=embed_scheduler deferred=",
        deferred,
        " drained=",
        drained,
        " limited=",
        limited,
        " reached=",
        reached,
        " anchor=",
        stable,
        " pins=",
        pinned
    )
in
    created
        + removed
        + hidden
        + closure
        + test_miss(deferred
            andalso drained
            andalso limited
            andalso tall
            andalso reached
            andalso stable
            andalso pinned)
end
