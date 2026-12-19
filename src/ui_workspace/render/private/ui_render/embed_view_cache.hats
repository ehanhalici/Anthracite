macdef MAX_EMBED_VIEW_ENTRIES = 128

(* Ready views kept by one trim. *)
typedef ViewCount = natLte(128)

macdef MAX_EMBED_VIEW_BYTES = 67108864LL
macdef EMBED_VIEW_OBJECT_ALLOWANCE_BYTES = 2048LL

fn view_path_copy(path: !Buf):<1> Buf = let
    var copy = buf_make(buf_len(path))
    val () = buffer_append_all(copy, path)
in
    copy
end

fn view_pending(state: !EmbedViewState):<> bool =
    case+ state of
    | EmbedViewPending() => true
    | EmbedViewReady(key, g) => false

fun cache_view_busy{n:nat} .<n>. (list: !ViewList(n), path: !Buf):<1> bool =
    case+ list of
    | ViewNil() => false
    | ViewCons(p, stamp, state, rest) => let
            val pending =
                case+ state of
                | EmbedViewPending() => true
                | EmbedViewReady(key, g) => false
        in
            (pending andalso buffer_equal_from(p, path, 0)) orelse cache_view_busy(rest, path)
        end

fun cache_view_source_active{n:nat} .<n>. (list: !ViewList(n), source: EmbedSourceStamp):<1> bool =
    case+ list of
    | ViewNil() => false
    | ViewCons(p, stamp, state, rest) => let
            val pending =
                case+ state of
                | EmbedViewPending() => true
                | EmbedViewReady(key, g) => false
        in
            (pending andalso embedded_source_equal(stamp, source))
                orelse cache_view_source_active(rest, source)
        end

fn cache_source_active(cache: !Cache, source: EmbedSourceStamp):<1> bool =
    cache_view_source_active(cache.views, source)

fun views_count_walk{n,a:nat | n + a <= VIEWS_MAX} .<n>. (
    list: !ViewList(n),
    a: int(a)
):<> int(n + a) =
    case+ list of
    | ViewNil() => a
    | ViewCons(_, _, _, rest) => views_count_walk(rest, a + 1)

implement cache_embed_view_count(cache) = views_count_walk(cache.views, 0)

(* Whether the list takes one more view. *)
fn views_room{n:nat | n <= VIEWS_MAX}(list: !ViewList(n)):<> bool(n < VIEWS_MAX) =
    views_count_walk(list, 0) < VIEWS_MAX

fn views_begin{n:nat | n <= VIEWS_MAX}(
    list: &ViewList(n) >> [m:nat | m <= VIEWS_MAX] ViewList(m),
    path: !Buf,
    stamp: EmbedSourceStamp
):<1> void =
    if views_room(list) then
        list := ViewCons(view_path_copy(path), stamp, EmbedViewPending(), list)
    else
        ()

(* A full list marks no pending view (VIEWS_MAX). *)
fn cache_view_begin(cache: &Cache >> _, path: !Buf, stamp: EmbedSourceStamp):<1> void =
    views_begin(cache.views, path, stamp)

(* Removes the pending view of path, in place (other cells are kept as they are). *)
fun views_end_at{n:nat} .<n>. (
    list: &ViewList(n) >> [m:nat | m <= n] ViewList(m),
    path: !Buf
):<1> void =
    case+ list of
    | ViewNil() => ()
    | @ViewCons{k}(p, _, state, rest) =>
        if view_pending(state) andalso buffer_equal_from(p, path, 0) then let
            val tail = rest
            val () = buf_free(p)
            val old = state
            val () = cache_view_release(old)
            val () = free@{k}{0}(list)
        in
            list := tail
        end else let
            val () = views_end_at(rest, path)
            prval () = fold@(list)
        in
            ()
        end

fn cache_view_end_at(cache: &Cache >> _, path: !Buf):<1> void = views_end_at(cache.views, path)

(* Unlinks the ready view of (path, stamp, key) in place and returns its geometry. *)
fn view_matches(
    saved: !Buf,
    old_stamp: EmbedSourceStamp,
    state: !EmbedViewState,
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
):<1> bool =
    case+ state of
    | EmbedViewPending() => false
    | EmbedViewReady(old_key, g) =>
        buffer_equal_from(saved, path, 0)
            andalso embedded_source_equal(old_stamp, stamp)
            andalso visual_key_context_matches(old_key, key)

(* What unlinking the view of (path, stamp, key) took: nothing (the list is as it was), or the
   cell, which held a ready view's geometry or a pending view (the list is one shorter). *)
datavtype ViewDetached(int) =
    | ViewKept(0) of ()
    | ViewTaken(1) of (DocGeometry)
    | ViewDropped(1) of ()

fun views_detach{n:nat} .<n>. (
    list: &ViewList(n) >> ViewList(n - j),
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
):<1> #[j:nat | j <= 1; j <= n] ViewDetached(j) =
    case+ list of
    | ViewNil() => ViewKept()
    | @ViewCons{k}(saved, old_stamp, state, rest) =>
        if view_matches(saved, old_stamp, state, path, stamp, key) then let
            val tail = rest
            val () = buf_free(saved)
            val old = state
            val () = free@{k}{0}(list)
            val () = list := tail
        in
            case+ old of
            | ~EmbedViewReady(k, geometry) => ViewTaken(geometry)
            | ~EmbedViewPending() => ViewDropped()
        end else let
            val r = views_detach(rest, path, stamp, key)
            prval () = fold@(list)
        in
            r
        end

(* Unlinks the ready view of (path, stamp, key) in place and returns its geometry. *)
fn views_take_at{n:nat}(
    list: &ViewList(n) >> [m:nat | m <= n] ViewList(m),
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
):<1> Option_vt(DocGeometry) =
    case+ views_detach(list, path, stamp, key) of
    | ~ViewKept() => None_vt()
    | ~ViewTaken(geometry) => Some_vt(geometry)
    | ~ViewDropped() => None_vt()

fn cache_view_take_at(
    cache: &Cache >> _,
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
):<1> Option_vt(DocGeometry) = views_take_at(cache.views, path, stamp, key)

(* The ready view of (path, stamp, key) moves to the front of the list under key: the cell taken
   out is put back, so the list keeps its length. *)
fn views_promote{n:nat | n <= VIEWS_MAX}(
    list: &ViewList(n) >> [m:nat | m <= VIEWS_MAX] ViewList(m),
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
):<1> void =
    case+ views_detach(list, path, stamp, key) of
    | ~ViewKept() => ()
    | ~ViewTaken(snapshot) =>
        list := ViewCons(view_path_copy(path), stamp, EmbedViewReady(key, snapshot), list)
    | ~ViewDropped() => ()

fn cache_view_restore{nD1,tD1:nat}(
    f: !Font,
    doc: !DocOf(nD1, tD1),
    cache: &Cache >> _,
    path: !Buf,
    width: PxNat
):<1> bool = let
    val stamp = memo_stamp(cache, path)
    val key = visual_layout_key(f, doc, width, ViewRead)
    val geometry = cache_view_take_at(cache, path, stamp, key)
in
    case+ geometry of
    | ~None_vt() => false
    | ~Some_vt(snapshot) => doc_geometry_put(doc, snapshot)
end

fn view_charge(path: !Buf, geometry: !DocGeometry):<1> MemBytes =
    mem_bytes_add(
        mem_bytes_add(doc_geometry_bytes(geometry), mem_bytes_of_size(buf_cap(path))),
        EMBED_VIEW_OBJECT_ALLOWANCE_BYTES
    )

fn view_pin_matches{b:bool}(
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey,
    pinned: !Buf,
    selection: !option_vt(EmbeddedSelection, b)
):<1> bool =
    case+ selection of
    | None_vt() => false
    | Some_vt(info) =>
        buffer_equal_from(path, pinned, 0)
            andalso embedded_source_equal(stamp, info.source)
            andalso visual_key_context_matches(key, info.view)

fun view_pin_charge{n:nat}{b:bool} .<n>. (
    list: !ViewList(n),
    pinned: !Buf,
    selection: !option_vt(EmbeddedSelection, b)
):<1> MemBytes =
    case+ list of
    | ViewNil() => 0LL
    | ViewCons(p, s, state, rest) => let
            val charge: MemBytes =
                case+ state of
                | EmbedViewPending() => 0LL
                | EmbedViewReady(key, geometry) =>
                    if view_pin_matches(p, s, key, pinned, selection) then
                        view_charge(p, geometry)
                    else
                        0LL
        in
            if g0int_gt_llint(charge, 0LL) andalso g0int_lte_llint(charge, MAX_EMBED_VIEW_BYTES)
            then
                charge
            else
                view_pin_charge(rest, pinned, selection)
        end

(* Keeps ready views while the count and byte limits hold (the pinned selection
   view is reserved first); frees the others in place. *)
fn view_retained{b:bool}(
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey,
    geometry: !DocGeometry,
    count: &ViewCount >> _,
    bytes: &MemBytes >> _,
    pinned: !Buf,
    selection: !option_vt(EmbeddedSelection, b),
    reserved: &bool >> _
):<1> bool = let
    val charge = view_charge(path, geometry)
in
    if reserved andalso view_pin_matches(path, stamp, key, pinned, selection) then let
        val () = reserved := false
    in
        true
    end else if count >= MAX_EMBED_VIEW_ENTRIES then
        false
    else if mem_bytes_add(bytes, charge) <= MAX_EMBED_VIEW_BYTES then let
        val () = count := count + 1
        val () = bytes := mem_bytes_add(bytes, charge)
    in
        true
    end else
        false
end

(* A pending view holds no geometry: it is kept and not counted. *)
fn view_kept{b:bool}(
    path: !Buf,
    stamp: EmbedSourceStamp,
    state: !EmbedViewState,
    count: &ViewCount >> _,
    bytes: &MemBytes >> _,
    pinned: !Buf,
    selection: !option_vt(EmbeddedSelection, b),
    reserved: &bool >> _
):<1> bool =
    case+ state of
    | EmbedViewPending() => true
    | EmbedViewReady(key, geometry) =>
        view_retained(path, stamp, key, geometry, count, bytes, pinned, selection, reserved)

fun views_trim_at{n:nat}{b:bool} .<n>. (
    list: &ViewList(n) >> [m:nat | m <= n] ViewList(m),
    count: &ViewCount >> _,
    bytes: &MemBytes >> _,
    pinned: !Buf,
    selection: !option_vt(EmbeddedSelection, b),
    reserved: &bool >> _
):<1> void =
    case+ list of
    | ViewNil() => ()
    | @ViewCons{k}(p, s, state, rest) => let
            val keep = view_kept(p, s, state, count, bytes, pinned, selection, reserved)
        in
            if keep then let
                val () = views_trim_at(rest, count, bytes, pinned, selection, reserved)
                prval () = fold@(list)
            in
                ()
            end else let
                val tail = rest
                val () = buf_free(p)
                val old = state
                val () = cache_view_release(old)
                val () = free@{k}{0}(list)
                val () = list := tail
            in
                views_trim_at(list, count, bytes, pinned, selection, reserved)
            end
        end

extern fun work_promote_views(cache: &Cache >> _):<1> void

fn trim_selected_views{b:bool}(
    cache: &Cache >> _,
    pinned: Buf,
    selection: option_vt(EmbeddedSelection, b)
):<1> void = let
    val reserve: MemBytes =
        if igt(buf_len(pinned), 0) then
            view_pin_charge(cache.views, pinned, selection)
        else
            0LL
    var bytes: MemBytes = reserve
    var reserved: bool = g0int_gt_llint(reserve, 0LL)
    var count: ViewCount = if reserved then 1 else 0
    val () = views_trim_at(cache.views, count, bytes, pinned, selection, reserved)
    val () = selection_info_dispose(selection)
in
    buf_free(pinned)
end

fn cache_trim_views_overflow(cache: &Cache >> _):<1> void = let
    val () = work_promote_views(cache)
    var pinned: Buf = buf_make(0)
    val () = cache_pin_path(cache, pinned)
    val selection = cache_pin_info(cache)
in
    trim_selected_views(cache, pinned, selection)
end

fn cache_trim_views(cache: &Cache >> _):<1> void = let
    val stats = cache_embed_stats(cache)
in
    if igt(stats.views, MAX_EMBED_VIEW_ENTRIES) orelse stats.viewBytes > MAX_EMBED_VIEW_BYTES then
        cache_trim_views_overflow(cache)
    else
        ()
end

(* A ready view at the front of the list; a full list keeps none and gives the geometry back. *)
fn views_store{n:nat | n <= VIEWS_MAX}(
    list: &ViewList(n) >> [m:nat | m <= VIEWS_MAX] ViewList(m),
    path: !Buf,
    stamp: EmbedSourceStamp,
    context: VisualKey,
    geometry: DocGeometry
):<1> Option_vt(DocGeometry) =
    if views_room(list) then let
        val () =
            list := ViewCons(view_path_copy(path), stamp, EmbedViewReady(context, geometry), list)
    in
        None_vt()
    end else
        Some_vt(geometry)

fn cache_view_store{nD1,tD1:nat}(
    cache: &Cache >> _,
    path: !Buf,
    stamp: EmbedSourceStamp,
    doc: !DocOf(nD1, tD1)
):<1> void = let
    val geometry = doc_geometry_take(doc)
    val key = doc_geometry_key(geometry)
in
    case+ key of
    | ~None_vt() => let
            val restored = doc_geometry_put(doc, geometry)
        in
            if restored then
                ()
            else
                cache_report(cache, ReportViewNodeCount())
        end
    | ~Some_vt(context) =>
        case+ views_store(cache.views, path, stamp, context, geometry) of
        | ~None_vt() => let
                val () = work_pin_add(cache.work, path, stamp, context)
            in
                cache_trim_views(cache)
            end
        | ~Some_vt(back) => let
                (* A full list keeps no view: the geometry goes back to its document; that is refused
                   only when the node count changed, as above, and the document keeps its own. *)
                (* refused: the document keeps its own geometry *)
                val _ = doc_geometry_put(doc, back)
            in
                ()
            end
end

(* The ready and pending views counted so far (a, b) and the bytes of the ready ones; every view
   counted is one cell of the list, so a + b + n stays within VIEWS_MAX. *)
fun view_cache_stats{n,a,b:nat | n + a + b <= VIEWS_MAX} .<n>. (
    list: !ViewList(n),
    views: int(a),
    pending: int(b),
    bytes: MemBytes
):<1> EmbedCacheStats =
    case+ list of
    | ViewNil() => @{documents = 0, views = views, pending = pending, viewBytes = bytes}
    | ViewCons(p, s, state, rest) =>
        case+ state of
        | EmbedViewPending() => view_cache_stats(rest, views, pending + 1, bytes)
        | EmbedViewReady(key, geometry) => view_cache_stats(
                rest,
                views + 1,
                pending,
                mem_bytes_add(bytes, view_charge(p, geometry))
            )

implement cache_embed_stats(cache) = let
    val counted = view_cache_stats(cache.views, 0, 0, 0LL)
in
    @{
        documents = count_embeds(cache.embeds, 0),
        views = counted.views,
        pending = counted.pending,
        viewBytes = counted.viewBytes
    }
end
