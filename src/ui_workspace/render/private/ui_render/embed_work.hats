(* The share of a pass before the shell measured any (cache_work_quota_default). *)
macdef EMBED_BACKGROUND_QUOTA = 8
macdef VISUAL_WRAP_BACKGROUND_QUOTA = 64
(* Below this size a full wrap costs less than a frame (~2 ms/KB in Release on the
   fixture), so small documents are shaped synchronously and finish in one frame. *)
macdef VISUAL_DEFER_MIN_BYTES = 4096
macdef EMBED_ESTIMATED_LINES = 4
(* An embed's frame is its text plus this much padding, half above the text and half below. *)
macdef EMBED_FRAME_PADDING_PIXELS = 8
macdef EMBED_FRAME_INSET_PIXELS = 4

(* Images sized to their column: the fit of every document unless a pass names a box. *)
fun image_fit_column(): ImageFit =
    @{to = ImageFitToColumn(), doc = the_null_ptr, most = 1, tallest = 0}

fun work_scope_empty(): EmbedWorkScope =
    @{
        active = false,
        document = the_null_ptr,
        anchorLine = ~1,
        scroll = 0,
        height = 0,
        foreground = true,
        childDelta = 0,
        band = EmbedWorkVisible()
    }

fun work_pins_free{n:nat} .<n>. (pins: EmbedPins(n)): void =
    case+ pins of
    | ~EmbedPinsNil() => ()
    | ~EmbedPinsCons(path, stamp, key, rest) => let
            val () = buf_free(path)
        in
            work_pins_free(rest)
        end

(* Unlinks every work entry in place. *)
fun work_remove_at{n:nat} .<n>. (cache: &CacheList(n) >> [m:nat] CacheList(m)): void =
    case+ cache of
    | CNil() => ()
    | @CWork{k}(_, pins, rest) => let
            val tail = rest
            val () = work_pins_free(pins)
            val () = free@{k}{0}(cache)
            val () = cache := tail
        in
            work_remove_at(cache)
        end
    | @CCons(_, _, _, _, rest) => let
            val () = work_remove_at(rest)
            prval () = fold@(cache)
        in
            ()
        end
    | @CEmbed(_, _, _, _, _, rest) => let
            val () = work_remove_at(rest)
            prval () = fold@(cache)
        in
            ()
        end
    | @CSelection(_, _, rest) => let
            val () = work_remove_at(rest)
            prval () = fold@(cache)
        in
            ()
        end
    | @CMemo(_, rest) => let
            val () = work_remove_at(rest)
            prval () = fold@(cache)
        in
            ()
        end
    | @CView(_, _, _, rest) => let
            val () = work_remove_at(rest)
            prval () = fold@(cache)
        in
            ()
        end

fun fresh_work{n:nat}(
    cache: &CacheList(n) >> [m:nat] CacheList(m),
    state: EmbedWorkState
): void = let
    val () = work_remove_at(cache)
in
    cache := CWork(state, EmbedPinsNil(), cache)
end

(* A frame that finds its work node at the head refreshes it in place (no node per frame). *)
implement cache_work_quota_default() =
    @{embeds = EMBED_BACKGROUND_QUOTA, lines = VISUAL_WRAP_BACKGROUND_QUOTA}

fun work_quota_none(): WorkQuota = @{embeds = 0, lines = 0}

implement cache_work_begin(cache, now, quota) = let
    val state: EmbedWorkState = @{
        enabled = true,
        quota = quota,
        pending = false,
        scope = work_scope_empty(),
        now = now,
        fit = image_fit_column()
    }
in
    case+ cache of
    | @CWork(old, pins, rest) => let
            val () = old := state
            val () = work_pins_free(pins)
            val () = pins := EmbedPinsNil()
            val () = work_remove_at(rest)
            prval () = fold@(cache)
        in
            ()
        end
    | CNil() => fresh_work(cache, state)
    | CCons(_, _, _, _, _) => fresh_work(cache, state)
    | CEmbed(_, _, _, _, _, _) => fresh_work(cache, state)
    | CSelection(_, _, _) => fresh_work(cache, state)
    | CMemo(_, _) => fresh_work(cache, state)
    | CView(_, _, _, _) => fresh_work(cache, state)
end

fun work_state{n:nat} .<n>. (cache: !CacheList(n)): EmbedWorkState =
    case+ cache of
    (* without a begun pass no background work is scheduled (the scope is inactive) *)
    | CNil() => @{
            enabled = false,
            quota = work_quota_none(),
            pending = false,
            scope = work_scope_empty(),
            now = 0L,
            fit = image_fit_column()
        }
    | CWork(state, pins, rest) => state
    | CCons(p, t, w, h, rest) => work_state(rest)
    | CEmbed(p, s, d, w, h, rest) => work_state(rest)
    | CSelection(s, p, rest) => work_state(rest)
    | CMemo(m, rest) => work_state(rest)
    | CView(p, s, state, rest) => work_state(rest)

fun work_update{n:nat} .<n>. (cache: !CacheList(n), state: EmbedWorkState): void =
    case+ cache of
    | CNil() => ()
    | @CWork(old, pins, rest) => (old := state; fold@(cache))
    | CCons(p, t, w, h, rest) => work_update(rest, state)
    | CEmbed(p, s, d, w, h, rest) => work_update(rest, state)
    | CSelection(s, p, rest) => work_update(rest, state)
    | CMemo(m, rest) => work_update(rest, state)
    | CView(p, s, view, rest) => work_update(rest, state)

fun work_scope(cache: !Cache): EmbedWorkScope = let
    val state = work_state(cache)
in
    state.scope
end

fun work_set_scope(cache: !Cache, scope: EmbedWorkScope): void = let
    var state: EmbedWorkState = work_state(cache)
    val () = state.scope := scope
in
    work_update(cache, state)
end

fun work_image_fit(cache: !Cache): ImageFit = let
    val state = work_state(cache)
in
    state.fit
end

(* Without a begun pass (no work node) the images keep their column: nothing is stored. *)
fun work_set_image_fit(cache: !Cache, fit: ImageFit): void = let
    var state: EmbedWorkState = work_state(cache)
    val () = state.fit := fit
in
    work_update(cache, state)
end

(* How the images of d are sized this pass: the box's height when the pass names d, else the
   column. *)
fun image_fit_for{nD1,tD1:nat}(cache: !Cache, d: !DocOf(nD1, tD1)): ImageFit = let
    val fit = work_image_fit(cache)
in
    case+ fit.to of
    | ImageFitToColumn() => fit
    | ImageFitToBox() =>
        if fit.doc = doc_identity(d) then
            fit
        else
            image_fit_column()
end

(* An image of the boxed document is high high at its column: the tallest of this pass. *)
fun work_image_fit_saw(cache: !Cache, high: int): void = let
    var fit: ImageFit = work_image_fit(cache)
in
    case+ fit.to of
    | ImageFitToColumn() => ()
    | ImageFitToBox() =>
        if igt(high, fit.tallest) then let
            val () = fit.tallest := high
        in
            work_set_image_fit(cache, fit)
        end else
            ()
end

fun work_mark_pending(cache: !Cache): void = let
    var state: EmbedWorkState = work_state(cache)
    val () = state.pending := true
in
    work_update(cache, state)
end

implement cache_work_pending(cache) = let
    val state = work_state(cache)
in
    state.pending
end

implement cache_work_mark_pending(cache) = work_mark_pending(cache)

implement cache_frame_now(cache) = let
    val state = work_state(cache)
in
    state.now
end

implement cache_work_left(cache) = let
    val state = work_state(cache)
in
    state.quota
end

(* The lines of the pass's quota a background wrap may shape. *)
fun work_lines_left(cache: !Cache): WorkUnits = let
    val state = work_state(cache)
in
    state.quota.lines
end

fun lines_after{l,s:nat | l <= WORK_QUOTA_MAX}(left: int(l), shaped: int(s)): WorkUnits =
    if shaped < left then
        arith_sub(left, shaped)
    else
        0

fun embeds_after{l:nat | l <= WORK_QUOTA_MAX}(left: int(l)): WorkUnits =
    if left > 0 then arith_sub(left, 1) else 0

(* A background wrap shaped `shaped` lines (the first one even on an empty quota). *)
fun work_spend_lines(cache: !Cache, shaped: Nat): void = let
    var state: EmbedWorkState = work_state(cache)
    val () = state.quota.lines := lines_after(state.quota.lines, shaped)
in
    work_update(cache, state)
end

(* A background embed spends one unit of the pass's quota; with none left it waits for the
   next frame (pending). *)
fun work_allow(cache: !Cache): bool = let
    var state: EmbedWorkState = work_state(cache)
in
    if not(state.scope.active) orelse state.scope.foreground then
        true
    else let
        val left = state.quota.embeds
        val allowed: bool = left > 0
        val () =
            if left > 0 then
                state.quota.embeds := embeds_after(left)
            else
                state.pending := true
        val () = work_update(cache, state)
    in
        allowed
    end
end

fun work_top{nD1,tD1:nat}(d: !DocOf(nD1, tD1), scope: EmbedWorkScope): int =
    iadd(
        if ilt(scope.anchorLine, 0) then
            0
        else
            doc_line_y(d, scope.anchorLine),
        scope.scroll
    )

fun work_visible{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    node: int(k),
    scope: EmbedWorkScope
): bool = let
    val top = work_top(d, scope)
    val y = doc_node_y_at(d, node)
in
    ilt(y, iadd(top, scope.height)) andalso igt(iadd(y, doc_node_height_at(d, node)), top)
end

fun work_in_band{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    node: int(k),
    cache: !Cache
): bool = let
    val scope = work_scope(cache)
in
    if not(scope.active) orelse scope.document <> doc_identity(d) then
        true
    else let
        val top = work_top(d, scope)
        val y = doc_node_y_at(d, node)
        val visible = work_visible(d, node, scope)
    in
        case+ scope.band of
        | EmbedWorkVisible() => visible
        | EmbedWorkOverscan() =>
            not(visible)
                andalso ilt(y, iadd(top, imul(scope.height, 2)))
                andalso igt(iadd(y, doc_node_height_at(d, node)), isub(top, scope.height))
    end
end

fun work_focus{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    node: int(k),
    cache: !Cache
): void = let
    var scope: EmbedWorkScope = work_scope(cache)
    val foreground = scope.foreground andalso work_visible(d, node, scope)
    val delta = isub(work_top(d, scope), doc_node_y_at(d, node))
    val () = scope.foreground := foreground
    val () = scope.childDelta := delta
in
    work_set_scope(cache, scope)
end

fun work_has_document{n:nat} .<n>. (
    cache: !CacheList(n),
    path: !Buf,
    stamp: EmbedSourceStamp
): bool =
    case+ cache of
    | CNil() => false
    | CWork(state, pins, rest) => work_has_document(rest, path, stamp)
    | CCons(p, t, w, h, rest) => work_has_document(rest, path, stamp)
    | CSelection(s, p, rest) => work_has_document(rest, path, stamp)
    | CMemo(m, rest) => work_has_document(rest, path, stamp)
    | CView(p, s, state, rest) => work_has_document(rest, path, stamp)
    | CEmbed(p, s, d, w, h, rest) =>
        (buffer_equal_from(p, path, 0) andalso embedded_source_equal(s, stamp))
            orelse work_has_document(rest, path, stamp)

fun work_pin_exists{n:nat} .<n>. (
    pins: !EmbedPins(n),
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
): bool =
    case+ pins of
    | EmbedPinsNil() => false
    | EmbedPinsCons(p, s, k, rest) =>
        (buffer_equal_from(p, path, 0)
            andalso embedded_source_equal(s, stamp)
            andalso visual_key_context_matches(k, key))
            orelse work_pin_exists(rest, path, stamp, key)

fun work_pins_known(
    pins: !EmbedPinsAll,
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
): bool = work_pin_exists(pins, path, stamp, key)

fun work_pins_push(
    pins: &EmbedPinsAll >> EmbedPinsAll,
    path: Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
): void = pins := EmbedPinsCons(path, stamp, key, pins)

fun work_pins_add(
    pins: &EmbedPinsAll >> EmbedPinsAll,
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
): void =
    if work_pins_known(pins, path, stamp, key) then
        ()
    else let
        var copy: Buf = buf_make(buf_len(path))
        val () = buffer_append_range(copy, path, 0, buf_len(path))
    in
        work_pins_push(pins, copy, stamp, key)
    end

fun work_pin_add{n:nat} .<n>. (
    cache: !CacheList(n),
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
): void =
    case+ cache of
    | CNil() => ()
    | @CWork(state, pins, rest) =>
        (* only the active foreground scope pins what it lays out *)
        if state.scope.active andalso state.scope.foreground then let
            val () = work_pins_add(pins, path, stamp, key)
        in
            fold@(cache)
        end else
            fold@(cache)
    | CCons(p, t, w, h, rest) => work_pin_add(rest, path, stamp, key)
    | CEmbed(p, s, d, w, h, rest) => work_pin_add(rest, path, stamp, key)
    | CSelection(s, p, rest) => work_pin_add(rest, path, stamp, key)
    | CMemo(m, rest) => work_pin_add(rest, path, stamp, key)
    | CView(p, s, state, rest) => work_pin_add(rest, path, stamp, key)

extern fun work_clone_pins(cache: !Cache): EmbedPinsAll
extern fun work_promote_documents(cache: &Cache >> _): void

fun work_paint_scope(cache: !Cache, delta: int, height: int): EmbedWorkScope = let
    val previous = work_scope(cache)
    var scope: EmbedWorkScope = previous
    val () = scope.childDelta := delta
    val () = scope.height := height
    val () = scope.foreground := true
    val () = work_set_scope(cache, scope)
in
    previous
end
