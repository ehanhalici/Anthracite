fun selection_info{n:nat} .<n>. (cache: !CacheList(n)): Option_vt(EmbeddedSelection) =
    case+ cache of
    | CNil() => None_vt()
    | CSelection(info, path, rest) => Some_vt(info)
    | CWork(state, pins, rest) => selection_info(rest)
    | CMemo(m, rest) => selection_info(rest)
    | CView(path, stamp, state, rest) => selection_info(rest)
    | CCons(path, tex, w, h, rest) => selection_info(rest)
    | CEmbed(path, stamp, doc, w, h, rest) => selection_info(rest)

implement cache_embed_selection_active(cache) =
    case+ selection_info(cache) of
    | ~None_vt() => false
    | ~Some_vt(info) => true

implement cache_embed_selection_dragged(cache) =
    case+ selection_info(cache) of
    | ~None_vt() => false
    | ~Some_vt(info) => info.dragged

implement selection_info_dispose(info) =
    case+ info of
    | ~None_vt() => ()
    | ~Some_vt(value) => ()

(* Unlinks every selection entry in place. *)
fun selection_remove_at{n:nat} .<n>. (cache: &CacheList(n) >> [m:nat] CacheList(m)): void =
    case+ cache of
    | CNil() => ()
    | @CWork(_, _, rest) => let
            val () = selection_remove_at(rest)
            prval () = fold@(cache)
        in
            ()
        end
    | @CMemo(_, rest) => let
            val () = selection_remove_at(rest)
            prval () = fold@(cache)
        in
            ()
        end
    | @CView(_, _, _, rest) => let
            val () = selection_remove_at(rest)
            prval () = fold@(cache)
        in
            ()
        end
    | @CCons(_, _, _, _, rest) => let
            val () = selection_remove_at(rest)
            prval () = fold@(cache)
        in
            ()
        end
    | @CEmbed(_, _, _, _, _, rest) => let
            val () = selection_remove_at(rest)
            prval () = fold@(cache)
        in
            ()
        end
    | @CSelection{k}(_, path, rest) => let
            val tail = rest
            val () = buf_free(path)
            val () = free@{k}{0}(cache)
            val () = cache := tail
        in
            selection_remove_at(cache)
        end

implement cache_clear_embed_selection(cache) = selection_remove_at(cache)

fun selection_same(a: EmbeddedSelection, b: EmbeddedSelection): bool =
    a.parent = b.parent
        andalso ieq(a.parentVersion, b.parentVersion)
        andalso ieq(a.node, b.node)
        andalso a.child = b.child
        andalso ieq(a.childVersion, b.childVersion)
        andalso embedded_source_equal(a.source, b.source)

fun selection_install(
    cache: &Cache >> _,
    info: EmbeddedSelection,
    path: !Buf,
    extend: Toggle
): bool = let
    val old = selection_info(cache)
    val allowed: bool =
        case+ old of
        | None_vt() => is_off(extend)
        | Some_vt(previous) => is_off(extend) orelse selection_same(previous, info)
in
    if allowed then let
        var updated: EmbeddedSelection = info
        val anchor: int =
            case+ old of
            | None_vt() => info.anchor
            | Some_vt(previous) => (
                    case+ extend of
                    | On() => previous.anchor
                    | Off() => info.anchor
                )
        val () = updated.anchor := anchor
        val () = updated.dragged := is_on(extend)
        var copy: Buf = buf_make(buf_len(path))
        val () = buffer_append_range(copy, path, 0, buf_len(path))
        val () = cache_clear_embed_selection(cache)
        val () = cache := CSelection(updated, copy, cache)
        val () = selection_info_dispose(old)
    in
        true
    end else let
        val () = selection_info_dispose(old)
    in
        false
    end
end

fun selection_node{nD1,tD1:nat}(
    cache: !Cache,
    parent: !DocOf(nD1, tD1),
    fallback: int,
    extend: Toggle
): int =
    if is_off(extend) then
        fallback
    else
        case+ selection_info(cache) of
        | ~None_vt() => ~1
        | ~Some_vt(info) =>
            if info.parent = doc_identity(parent)
                andalso ieq(info.parentVersion, doc_parse_generation(parent))
            then
                info.node
            else
                ~1

(* An embed box as clicks see it: the text starts at y, the child document is cached at width and
   laid out at textw. *)
typedef EmbedHitBox = @{
    x = int,
    y = int,
    width = int,
    textw = int,
    scroll = int,
    lh = PxSumNat
}

fun embed_hit_box_of(box: EmbedBox, scroll: int, lh: PxSumNat): EmbedHitBox =
    @{x = box.x, y = box.contenty, width = box.colw, textw = box.textw, scroll = scroll, lh = lh}

#include "ui_workspace/render/private/ui_render/embed_navigation.hats"

fun select_child{nD1,tD1,nD2,tD2:nat}(
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    node: int,
    child: !DocOf(nD2, tD2),
    anchor: !Buf,
    path: !Buf,
    box: EmbedHitBox,
    x: int,
    y: int,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    extend: Toggle
): bool = let
    val height = prepare_embed_hit_view(
        f,
        r,
        child,
        path,
        anchor,
        embed_scope(parent, node),
        box,
        vault,
        cache
    )
    val target = embedded_target(child, embed_scope(parent, node), anchor)
    val scroll = doc_line_y(child, doc_line_of(child, target.start))
    val content_h = embedded_target_height(child, target, box.lh)
    val hit_y = imin(isub(iadd(box.y, content_h), 1), imax(box.y, y))
    val raw = visual_click_source(
        f,
        child,
        x,
        hit_y,
        embed_text_x(f, box.x),
        box.y,
        scroll,
        box.lh,
        scratch
    )
    val offset = imin(target.finish, imax(target.start, raw))
    var link: EmbedLinkHit = link_hit_none()
    val () = (
        case+ extend of
        | On() => ()
        | Off() =>
            link := embed_link_hit(f, r, child, path, target, box, x, y, vault, cache, scratch)
    )
    val info: EmbeddedSelection = @{
        parent = doc_identity(parent),
        parentVersion = doc_parse_generation(parent),
        node = node,
        child = doc_identity(child),
        childVersion = doc_parse_generation(child),
        anchor = offset,
        caret = offset,
        start = target.start,
        finish = target.finish,
        dragged = false,
        source = memo_stamp(cache, path),
        view = visual_layout_key(f, child, box.textw, ViewRead),
        link = link
    }
in
    if target.found then
        selection_install(cache, info, path, extend)
    else
        false
end

fun select_path{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    node: int,
    anchor: !Buf,
    path: !Buf,
    box: EmbedHitBox,
    x: int,
    y: int,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    extend: Toggle
): bool = let
    val outer = doc_embed_level(parent)
in
    case+ embed_source(cache, path, outer) of
    | ~EmbedTooDeep() => false
    | ~EmbedPending() => false
    | ~EmbedMissing() => false
    | ~EmbedReady(stamp) => (
            case+ embed_take(cache, path, stamp, outer + 1) of
            | ~EmbedTaken(child) => let
                    val selected = select_child(
                        f,
                        r,
                        parent,
                        node,
                        child,
                        anchor,
                        path,
                        box,
                        x,
                        y,
                        vault,
                        cache,
                        scratch,
                        extend
                    )
                    val () = save_embed_cache(cache, path, stamp, child, box.width, box.lh)
                in
                    selected
                end
            | ~EmbedAsked() => false
            | ~EmbedUnread() => false
        )
end

(* The box the text of embed node nx is hit in: its parent drawn from top (scrolled by scroll)
   in a pane at ox, width wide. *)
fun embed_hit_box{nD1,tD1:nat}{nx:nat | nx < nD1}(
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    nx: int(nx),
    ox: int,
    width: int,
    top: int,
    scroll: int,
    lh: PxSumNat
): EmbedHitBox =
    embed_hit_box_of(
        embed_box(
            f,
            r,
            parent,
            nx,
            ox,
            width,
            doc_text_colx(f, r, parent, ox, width),
            isub(iadd(top, doc_node_y_at(parent, nx)), scroll),
            doc_node_height_at(parent, nx),
            lh
        ),
        scroll,
        lh
    )

(* The link under (x, y) inside the embedded document child (its own embeds searched too). *)
fun embed_child_link{nD1,tD1,nD2,tD2:nat}{nx:nat | nx < nD1}(
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    node: int(nx),
    child: !DocOf(nD2, tD2),
    anchor: !Buf,
    path: !Buf,
    box: EmbedHitBox,
    x: int,
    y: int,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): EmbedLinkHit = let
    val scope = embed_scope(parent, node)
    val height = prepare_embed_hit_view(f, r, child, path, anchor, scope, box, vault, cache)
    val target = embedded_target(child, scope, anchor)
in
    embed_link_hit(f, r, child, path, target, box, x, y, vault, cache, scratch)
end

(* The link under (x, y) in the note at path the embed node shows, taken from the embed cache
   and given back; none when the note is not there or nested too deep. *)
fun embed_path_link{nD1,tD1:nat}{nx:nat | nx < nD1}(
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    node: int(nx),
    anchor: !Buf,
    path: !Buf,
    box: EmbedHitBox,
    x: int,
    y: int,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): EmbedLinkHit = let
    val outer = doc_embed_level(parent)
in
    case+ embed_source(cache, path, outer) of
    | ~EmbedTooDeep() => link_hit_none()
    | ~EmbedPending() => link_hit_none()
    | ~EmbedMissing() => link_hit_none()
    | ~EmbedReady(stamp) => (
            case+ embed_take(cache, path, stamp, outer + 1) of
            | ~EmbedTaken(child) => let
                    val hit = embed_child_link(
                        f,
                        r,
                        parent,
                        node,
                        child,
                        anchor,
                        path,
                        box,
                        x,
                        y,
                        vault,
                        cache,
                        scratch
                    )
                    val () = save_embed_cache(cache, path, stamp, child, box.width, box.lh)
                in
                    hit
                end
            | ~EmbedAsked() => link_hit_none()
            | ~EmbedUnread() => link_hit_none()
        )
end

(* The link drawn under (x, y) inside the embed node nx of parent, parent drawn from top
   (scrolled by scroll) in a pane at ox, width wide: the hover finds a link in an embed the way
   a click does (embed_link_hit). *)
fun embed_point_link{nD1,tD1:nat}{nx:nat | nx < nD1}(
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    nx: int(nx),
    x: int,
    y: int,
    ox: int,
    width: int,
    top: int,
    scroll: int,
    lh: PxSumNat,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): EmbedLinkHit = let
    val box =
        embed_hit_box(f, r, parent, nx, ox, width, top, scroll, font_pane_document_line_px(f, lh))
    val (shown, relative, full, anchor) = resolve_embed_paths(parent, nx, vault, cache)
    var hit: EmbedLinkHit = link_hit_none()
    val () =
        if igt(buf_len(shown), 0) then
            hit :=
                embed_path_link(f, r, parent, nx, anchor, shown, box, x, y, vault, cache, scratch)
        else
            ()
    val () = release_embed_paths(shown, relative, full, anchor)
in
    hit
end

fun select_document{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    x: int,
    y: int,
    ox: int,
    width: int,
    scroll: int,
    lh: PxSumNat,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    extend: Toggle
): bool = let
    val hit = (
        case+ node_covering(parent, y, UI_TOPBAR_HEIGHT, scroll) of
          ~Some_vt(x) => x
        | ~None_vt() => ~1
    )
    val node = selection_node(cache, parent, hit, extend)
in
    case+ node_ix(doc_node_count(parent), node) of
    | @{found = false, at = _} => false
    | @{found = true, at = nx} =>
        if not(is_kind(doc_node_kind_at(parent, nx), KEmbed)) then
            false
        else let
            val box = embed_hit_box(f, r, parent, nx, ox, width, UI_TOPBAR_HEIGHT, scroll, lh)
            val (shown, relative, full, anchor) = resolve_embed_paths(parent, node, vault, cache)
            val selected =
                if igt(buf_len(shown), 0) then
                    select_path(
                        f,
                        r,
                        parent,
                        node,
                        anchor,
                        shown,
                        box,
                        x,
                        y,
                        vault,
                        cache,
                        scratch,
                        extend
                    )
                else
                    false
            val () = release_embed_paths(shown, relative, full, anchor)
        in
            selected
        end
end

fun select_tab{n:nat} .<n>. (
    f: !Font,
    r: !Rend,
    tabs: !TabList(n),
    index: int,
    x: int,
    y: int,
    ox: int,
    width: int,
    lh: PxSumNat,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    extend: Toggle
): bool =
    case+ tabs of
    | TNil() => false
    | TCons(doc, path, title, scroll, rest) =>
        if ieq(index, 0) then
            select_document(f, r, doc, x, y, ox, width, scroll, lh, vault, cache, scratch, extend)
        else
            select_tab(
                f,
                r,
                rest,
                isub(index, 1),
                x,
                y,
                ox,
                width,
                lh,
                vault,
                cache,
                scratch,
                extend
            )

implement tabs_embed_select(f, r, tabs, index, x, y, ox, width, lh, vault, cache, scratch, extend) =
    select_tab(
        f,
        r,
        tabs,
        index,
        x,
        y,
        ox,
        width,
        font_pane_document_line_px(f, lh),
        vault,
        cache,
        scratch,
        extend
    )

implement draw_embed_selection(
    f,
    r,
    cache,
    parent,
    node,
    child,
    colx,
    oy,
    scroll,
    lh,
    ph,
    scratch
) =
    case+ selection_info(cache) of
    | ~None_vt() => ()
    | ~Some_vt(info) =>
        if info.parent <> doc_identity(parent)
            orelse ine(info.parentVersion, doc_parse_generation(parent))
            orelse ine(info.node, node)
            orelse info.child <> doc_identity(child)
            orelse ine(info.childVersion, doc_parse_generation(child))
            orelse not(cache_view_source_active(cache, info.source))
        then
            ()
        else
            visual_draw_band(
                f,
                r,
                child,
                imin(info.anchor, info.caret),
                imax(info.anchor, info.caret),
                colx,
                oy,
                scroll,
                lh,
                ph,
                0,
                lh,
                col_sel(),
                scratch
            )

fun copy_projected{nD1,tD1:nat}(
    child: !DocOf(nD1, tD1),
    info: EmbeddedSelection,
    destination: &Buf >> _
): bool =
    if info.child <> doc_identity(child) orelse ine(info.childVersion, doc_parse_generation(child))
    then
        false
    else let
        val rows = visual_projection_make(child, info.view)
        val+ VisualRows(text, map, lines, data, n, key, plans) = rows
        val @(ok_a, a) = visual_rows_offset(rows, imin(info.anchor, info.caret))
        val @(ok_b, b) = visual_rows_offset(rows, imax(info.anchor, info.caret))
        val () = buffer_clear(destination)
        val copied = ok_a andalso ok_b andalso ilt(a, b)
        val () =
            if copied then
                buffer_append_range(destination, text, a, isub(b, a))
            else
                ()
        val () = visual_rows_dispose(rows)
    in
        copied
    end

fun copy_document{n:nat} .<n>. (
    cache: !CacheList(n),
    path: !Buf,
    info: EmbeddedSelection,
    current: EmbedSourceStamp,
    destination: &Buf >> _
): bool =
    case+ cache of
    | CNil() => false
    | CSelection(selection, saved, rest) => copy_document(rest, path, info, current, destination)
    | CWork(state, pins, rest) => copy_document(rest, path, info, current, destination)
    | CMemo(m, rest) => copy_document(rest, path, info, current, destination)
    | CView(saved, stamp, state, rest) => copy_document(rest, path, info, current, destination)
    | CCons(saved, tex, w, h, rest) => copy_document(rest, path, info, current, destination)
    | CEmbed(saved, stamp, doc, w, h, rest) =>
        if buffer_equal_from(path, saved, 0) then
            if embedded_source_equal(stamp, info.source)
                andalso embedded_source_equal(stamp, current)
            then
                copy_projected(doc, info, destination)
            else
                false
        else
            copy_document(rest, path, info, current, destination)

fun selection_path{n:nat} .<n>. (
    cache: !CacheList(n),
    destination: &Buf >> _
): Option_vt(EmbeddedSelection) =
    case+ cache of
    | CNil() => None_vt()
    | CSelection(info, path, rest) => let
            val () = buffer_append_range(destination, path, 0, buf_len(path))
        in
            Some_vt(info)
        end
    | CWork(state, pins, rest) => selection_path(rest, destination)
    | CMemo(m, rest) => selection_path(rest, destination)
    | CView(path, stamp, state, rest) => selection_path(rest, destination)
    | CCons(path, tex, w, h, rest) => selection_path(rest, destination)
    | CEmbed(path, stamp, doc, w, h, rest) => selection_path(rest, destination)

fun copy_selected(cache: &Cache >> _, destination: &Buf >> _): bool = let
    var path: Buf = buf_make(0)
    val selection = selection_path(cache, path)
    val copied: bool =
        case+ selection of
        | ~None_vt() => false
        | ~Some_vt(info) => let
                val current = memo_stamp(cache, path)
            in
                copy_document(cache, path, info, current, destination)
            end
    val () = buf_free(path)
in
    copied
end

implement cache_copy_embed_selection(cache, destination) = copy_selected(cache, destination)

implement cache_pin_path(cache, path) = let
    val selection = selection_path(cache, path)
in
    selection_info_dispose(selection)
end

implement cache_pin_info(cache) = selection_info(cache)

implement cache_embed_navigation(cache, vault, path, anchor) =
    case+ selection_info(cache) of
    | ~None_vt() => EmbedNavigationNone()
    | ~Some_vt(info) =>
        if info.dragged then
            EmbedNavigationNone()
        else if ilt(info.link.node, 0) then
            EmbedNavigationNone()
        else
            embed_link_resolve(cache, info.link, vault, path, anchor)
