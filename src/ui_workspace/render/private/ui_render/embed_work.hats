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
fn image_fit_column():<> ImageFit =
    @{to = ImageFitToColumn(), doc = the_null_ptr, most = 1, tallest = 0}

fn work_scope_empty():<> EmbedWorkScope =
    @{
        active = false,
        document = the_null_ptr,
        anchorLine = ~1,
        scroll = 0LL,
        height = 0,
        foreground = true,
        childDelta = 0,
        band = EmbedWorkVisible()
    }

fun work_pins_free{n:nat} .<n>. (pins: EmbedPins(n)):<1> void =
    case+ pins of
    | ~EmbedPinsNil() => ()
    | ~EmbedPinsCons(path, stamp, key, rest) => let
            val () = buf_free(path)
        in
            work_pins_free(rest)
        end

(* Unlinks every work entry in place. *)
fun work_remove_at{n:nat} .<n>. (list: &WorkList(n) >> [m:nat] WorkList(m)):<1> void =
    case+ list of
    | WorkNil() => ()
    | @WorkCons{k}(_, pins, rest) => let
            val tail = rest
            val () = work_pins_free(pins)
            val () = free@{k}{0}(list)
            val () = list := tail
        in
            work_remove_at(list)
        end

(* A frame that finds its work node at the head refreshes it in place (no node per frame). *)
implement cache_work_quota_default() =
    @{embeds = EMBED_BACKGROUND_QUOTA, lines = VISUAL_WRAP_BACKGROUND_QUOTA}

fn work_quota_none():<> WorkQuota = @{embeds = 0, lines = 0}

fn work_begin_at{n:nat}(list: &WorkList(n) >> [m:nat] WorkList(m), state: EmbedWorkState):<1> void =
    case+ list of
    | @WorkCons(old, pins, rest) => let
            val () = old := state
            val () = work_pins_free(pins)
            val () = pins := EmbedPinsNil()
            val () = work_remove_at(rest)
            prval () = fold@(list)
        in
            ()
        end
    | WorkNil() => list := WorkCons(state, EmbedPinsNil(), list)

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
    work_begin_at(cache.work, state)
end

fn work_state_at{n:nat}(list: !WorkList(n)):<> EmbedWorkState =
    case+ list of
    (* without a begun pass no background work is scheduled (the scope is inactive) *)
    | WorkNil() => @{
            enabled = false,
            quota = work_quota_none(),
            pending = false,
            scope = work_scope_empty(),
            now = 0LL,
            fit = image_fit_column()
        }
    | WorkCons(state, pins, rest) => state

fn work_state(cache: !Cache):<> EmbedWorkState = work_state_at(cache.work)

fn work_update_at{n:nat}(list: !WorkList(n), state: EmbedWorkState):<!wrt> void =
    case+ list of
    | WorkNil() => ()
    | @WorkCons(old, pins, rest) => (old := state; fold@(list))

fn work_update(cache: !Cache, state: EmbedWorkState):<!wrt> void = work_update_at(cache.work, state)

fn work_scope(cache: !Cache):<> EmbedWorkScope = let
    val state = work_state(cache)
in
    state.scope
end

fn work_set_scope(cache: !Cache, scope: EmbedWorkScope):<!wrt> void = let
    var state: EmbedWorkState = work_state(cache)
    val () = state.scope := scope
in
    work_update(cache, state)
end

fn work_image_fit(cache: !Cache):<> ImageFit = let
    val state = work_state(cache)
in
    state.fit
end

(* Without a begun pass (no work node) the images keep their column: nothing is stored. *)
fn work_set_image_fit(cache: !Cache, fit: ImageFit):<!wrt> void = let
    var state: EmbedWorkState = work_state(cache)
    val () = state.fit := fit
in
    work_update(cache, state)
end

(* How the images of d are sized this pass: the box's height when the pass names d, else the
   column. *)
fn image_fit_for{nD1,tD1:nat}(cache: !Cache, d: !DocOf(nD1, tD1)):<!ntm> ImageFit = let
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
fn work_image_fit_saw(cache: !Cache, high: PxNat):<1> void = let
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

fn work_mark_pending(cache: !Cache):<!wrt> void = let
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
fn work_lines_left(cache: !Cache):<> WorkUnits = let
    val state = work_state(cache)
in
    state.quota.lines
end

fn lines_after{l,s:nat | l <= WORK_QUOTA_MAX}(left: int(l), shaped: int(s)):<> WorkUnits =
    if shaped < left then
        arith_sub(left, shaped)
    else
        0

fn embeds_after{l:nat | l <= WORK_QUOTA_MAX}(left: int(l)):<> WorkUnits =
    if left > 0 then arith_sub(left, 1) else 0

(* A background wrap shaped `shaped` lines (the first one even on an empty quota). *)
fn work_spend_lines(cache: !Cache, shaped: Nat):<!wrt> void = let
    var state: EmbedWorkState = work_state(cache)
    val () = state.quota.lines := lines_after(state.quota.lines, shaped)
in
    work_update(cache, state)
end

(* A background embed spends one unit of the pass's quota; with none left it waits for the
   next frame (pending). *)
fn work_allow(cache: !Cache):<!wrt> bool = let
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

fn work_top{nD1,tD1:nat}(d: !DocOf(nD1, tD1), scope: EmbedWorkScope):<1> DocViewY = let
    val line = scope.anchorLine
in
    if line < 0 then
        scope.scroll
    else
        doc_line_top(d, line) + scope.scroll
end

fn work_visible{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    node: int(k),
    scope: EmbedWorkScope
):<1> bool = let
    val top = work_top(d, scope)
    val y = doc_node_top_at(d, node)
in
    y < top + llint_of_int(scope.height) andalso y + doc_node_extent_at(d, node) > top
end

fn work_in_band{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    node: int(k),
    cache: !Cache
):<1> bool = let
    val scope = work_scope(cache)
in
    if not(scope.active) orelse scope.document <> doc_identity(d) then
        true
    else let
        val top = work_top(d, scope)
        val y = doc_node_top_at(d, node)
        val height = llint_of_int(scope.height)
        val visible = work_visible(d, node, scope)
    in
        case+ scope.band of
        | EmbedWorkVisible() => visible
        | EmbedWorkOverscan() =>
            not(visible)
                andalso y < top + height * 2LL
                andalso y + doc_node_extent_at(d, node) > top - height
    end
end

fn work_focus{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    node: int(k),
    cache: !Cache
):<1> void = let
    var scope: EmbedWorkScope = work_scope(cache)
    val foreground = scope.foreground andalso work_visible(d, node, scope)
    val delta = docpx_offset(work_top(d, scope), doc_node_top_at(d, node))
    val () = scope.foreground := foreground
    val () = scope.childDelta := delta
in
    work_set_scope(cache, scope)
end

fun work_has_document{n:nat} .<n>. (
    list: !EmbedList(n),
    path: !Buf,
    stamp: EmbedSourceStamp
):<1> bool =
    case+ list of
    | EmbedNil() => false
    | EmbedCons(p, s, d, w, h, rest) =>
        (buffer_equal_from(p, path, 0) andalso embedded_source_equal(s, stamp))
            orelse work_has_document(rest, path, stamp)

fun work_pin_exists{n:nat} .<n>. (
    pins: !EmbedPins(n),
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
):<1> bool =
    case+ pins of
    | EmbedPinsNil() => false
    | EmbedPinsCons(p, s, k, rest) =>
        (buffer_equal_from(p, path, 0)
            andalso embedded_source_equal(s, stamp)
            andalso visual_key_context_matches(k, key))
            orelse work_pin_exists(rest, path, stamp, key)

fn work_pins_known(
    pins: !EmbedPinsAll,
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
):<1> bool = work_pin_exists(pins, path, stamp, key)

fn work_pins_push(
    pins: &EmbedPinsAll >> EmbedPinsAll,
    path: Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
):<!wrt> void = pins := EmbedPinsCons(path, stamp, key, pins)

fn work_pins_add(
    pins: &EmbedPinsAll >> EmbedPinsAll,
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
):<1> void =
    if work_pins_known(pins, path, stamp, key) then
        ()
    else let
        var copy: Buf = buf_make(buf_len(path))
        val () = buffer_append_all(copy, path)
    in
        work_pins_push(pins, copy, stamp, key)
    end

fn work_pin_add{n:nat}(
    list: !WorkList(n),
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
):<1> void =
    case+ list of
    | WorkNil() => ()
    | @WorkCons(state, pins, rest) =>
        (* only the active foreground scope pins what it lays out *)
        if state.scope.active andalso state.scope.foreground then let
            val () = work_pins_add(pins, path, stamp, key)
        in
            fold@(list)
        end else
            fold@(list)

extern fun work_clone_pins(cache: !Cache):<1> EmbedPinsAll
extern fun work_promote_documents(cache: &Cache >> _):<1> void

fn work_paint_scope(cache: !Cache, delta: WindowY, height: WindowH):<!wrt> EmbedWorkScope = let
    val previous = work_scope(cache)
    var scope: EmbedWorkScope = previous
    val () = scope.childDelta := delta
    val () = scope.height := height
    val () = scope.foreground := true
    val () = work_set_scope(cache, scope)
in
    previous
end
