macdef MAX_EMBED_VIEW_ENTRIES = 128

(* Ready views kept by one trim. *)
typedef ViewCount = natLte(128)

macdef MAX_EMBED_VIEW_BYTES = 67108864LL
macdef EMBED_VIEW_OBJECT_ALLOWANCE_BYTES = 2048LL

fun view_path_copy(path: !Buf): Buf = let
    var copy = buf_make(buf_len(path))
    val () = buffer_append_range(copy, path, 0, buf_len(path))
in
    copy
end

fun view_pending(state: !EmbedViewState): bool =
    case+ state of
    | EmbedViewPending() => true
    | EmbedViewReady(key, g) => false

fun cache_view_busy{n:nat} .<n>. (list: !ViewList(n), path: !Buf): bool =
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

fun cache_view_source_active{n:nat} .<n>. (list: !ViewList(n), source: EmbedSourceStamp): bool =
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

fun cache_source_active(cache: !Cache, source: EmbedSourceStamp): bool =
    cache_view_source_active(cache.views, source)

fun cache_view_begin(cache: &Cache >> _, path: !Buf, stamp: EmbedSourceStamp): void =
    cache.views := ViewCons(view_path_copy(path), stamp, EmbedViewPending(), cache.views)

(* Removes the pending view of path, in place (other cells are kept as they are). *)
fun views_end_at{n:nat} .<n>. (list: &ViewList(n) >> [m:nat] ViewList(m), path: !Buf): void =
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

fun cache_view_end_at(cache: &Cache >> _, path: !Buf): void = views_end_at(cache.views, path)

(* Unlinks the ready view of (path, stamp, key) in place and returns its geometry. *)
fun view_matches(
    saved: !Buf,
    old_stamp: EmbedSourceStamp,
    state: !EmbedViewState,
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
): bool =
    case+ state of
    | EmbedViewPending() => false
    | EmbedViewReady(old_key, g) =>
        buffer_equal_from(saved, path, 0)
            andalso embedded_source_equal(old_stamp, stamp)
            andalso visual_key_context_matches(old_key, key)

fun views_take_at{n:nat} .<n>. (
    list: &ViewList(n) >> [m:nat] ViewList(m),
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
): Option_vt(DocGeometry) =
    case+ list of
    | ViewNil() => None_vt()
    | @ViewCons{k}(saved, old_stamp, state, rest) =>
        if view_matches(saved, old_stamp, state, path, stamp, key) then let
            val tail = rest
            val () = buf_free(saved)
            val old = state
            val () = free@{k}{0}(list)
            val () = list := tail
        in
            case+ old of
            | ~EmbedViewReady(k, geometry) => Some_vt(geometry)
            | ~EmbedViewPending() => None_vt()
        end else let
            val r = views_take_at(rest, path, stamp, key)
            prval () = fold@(list)
        in
            r
        end

fun cache_view_take_at(
    cache: &Cache >> _,
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey
): Option_vt(DocGeometry) = views_take_at(cache.views, path, stamp, key)

fun cache_view_restore{nD1,tD1:nat}(
    f: !Font,
    doc: !DocOf(nD1, tD1),
    cache: &Cache >> _,
    path: !Buf,
    width: PxNat
): bool = let
    val stamp = memo_stamp(cache, path)
    val key = visual_layout_key(f, doc, width, ViewRead)
    val geometry = cache_view_take_at(cache, path, stamp, key)
in
    case+ geometry of
    | ~None_vt() => false
    | ~Some_vt(snapshot) => doc_geometry_put(doc, snapshot)
end

fun view_charge(path: !Buf, geometry: !DocGeometry): llint =
    doc_geometry_bytes(geometry)
        + g0int2int_int_llint(buf_cap(path))
        + EMBED_VIEW_OBJECT_ALLOWANCE_BYTES

fun view_pin_matches{b:bool}(
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey,
    pinned: !Buf,
    selection: !option_vt(EmbeddedSelection, b)
): bool =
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
): llint =
    case+ list of
    | ViewNil() => 0LL
    | ViewCons(p, s, state, rest) => let
            val charge: llint =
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
fun view_retained{b:bool}(
    path: !Buf,
    stamp: EmbedSourceStamp,
    key: VisualKey,
    geometry: !DocGeometry,
    count: &ViewCount >> _,
    bytes: &llint >> _,
    pinned: !Buf,
    selection: !option_vt(EmbeddedSelection, b),
    reserved: &bool >> _
): bool = let
    val charge = view_charge(path, geometry)
in
    if reserved andalso view_pin_matches(path, stamp, key, pinned, selection) then let
        val () = reserved := false
    in
        true
    end else if count >= MAX_EMBED_VIEW_ENTRIES then
        false
    else if bytes + charge <= MAX_EMBED_VIEW_BYTES then let
        val () = count := count + 1
        val () = bytes := bytes + charge
    in
        true
    end else
        false
end

(* A pending view holds no geometry: it is kept and not counted. *)
fun view_kept{b:bool}(
    path: !Buf,
    stamp: EmbedSourceStamp,
    state: !EmbedViewState,
    count: &ViewCount >> _,
    bytes: &llint >> _,
    pinned: !Buf,
    selection: !option_vt(EmbeddedSelection, b),
    reserved: &bool >> _
): bool =
    case+ state of
    | EmbedViewPending() => true
    | EmbedViewReady(key, geometry) =>
        view_retained(path, stamp, key, geometry, count, bytes, pinned, selection, reserved)

fun views_trim_at{n:nat}{b:bool} .<n>. (
    list: &ViewList(n) >> [m:nat] ViewList(m),
    count: &ViewCount >> _,
    bytes: &llint >> _,
    pinned: !Buf,
    selection: !option_vt(EmbeddedSelection, b),
    reserved: &bool >> _
): void =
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

extern fun work_promote_views(cache: &Cache >> _): void

fun trim_selected_views{b:bool}(
    cache: &Cache >> _,
    pinned: Buf,
    selection: option_vt(EmbeddedSelection, b)
): void = let
    val reserve: llint =
        if igt(buf_len(pinned), 0) then
            view_pin_charge(cache.views, pinned, selection)
        else
            0LL
    var bytes: llint = reserve
    var reserved: bool = g0int_gt_llint(reserve, 0LL)
    var count: ViewCount = if reserved then 1 else 0
    val () = views_trim_at(cache.views, count, bytes, pinned, selection, reserved)
    val () = selection_info_dispose(selection)
in
    buf_free(pinned)
end

fun cache_trim_views_overflow(cache: &Cache >> _): void = let
    val () = work_promote_views(cache)
    var pinned: Buf = buf_make(0)
    val () = cache_pin_path(cache, pinned)
    val selection = cache_pin_info(cache)
in
    trim_selected_views(cache, pinned, selection)
end

fun cache_trim_views(cache: &Cache >> _): void = let
    val stats = cache_embed_stats(cache)
in
    if igt(stats.views, MAX_EMBED_VIEW_ENTRIES) orelse stats.viewBytes > MAX_EMBED_VIEW_BYTES then
        cache_trim_views_overflow(cache)
    else
        ()
end

fun cache_view_store{nD1,tD1:nat}(
    cache: &Cache >> _,
    path: !Buf,
    stamp: EmbedSourceStamp,
    doc: !DocOf(nD1, tD1)
): void = let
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
                println!("event=view_geometry status=rejected reason=node_count_changed")
        end
    | ~Some_vt(context) => let
            val () = work_pin_add(cache.work, path, stamp, context)
            val () =
                cache.views := ViewCons(
                    view_path_copy(path),
                    stamp,
                    EmbedViewReady(context, geometry),
                    cache.views
                )
        in
            cache_trim_views(cache)
        end
end

fun view_stats_add(state: !EmbedViewState, path: !Buf, stats: EmbedCacheStats): EmbedCacheStats =
    case+ state of
    | EmbedViewPending() => @{
            documents = stats.documents,
            views = stats.views,
            pending = iadd(stats.pending, 1),
            viewBytes = stats.viewBytes
        }
    | EmbedViewReady(key, geometry) => @{
            documents = stats.documents,
            views = iadd(stats.views, 1),
            pending = stats.pending,
            viewBytes =
                stats.viewBytes
                    + doc_geometry_bytes(geometry)
                    + g0int2int_int_llint(buf_cap(path))
                    + EMBED_VIEW_OBJECT_ALLOWANCE_BYTES
        }

fun view_cache_stats{n:nat} .<n>. (list: !ViewList(n), stats: EmbedCacheStats): EmbedCacheStats =
    case+ list of
    | ViewNil() => stats
    | ViewCons(p, s, state, rest) => view_cache_stats(rest, view_stats_add(state, p, stats))

implement cache_embed_stats(cache) = let
    val counted =
        view_cache_stats(cache.views, @{documents = 0, views = 0, pending = 0, viewBytes = 0LL})
in
    @{
        documents = count_embeds(cache.embeds, counted.documents),
        views = counted.views,
        pending = counted.pending,
        viewBytes = counted.viewBytes
    }
end
