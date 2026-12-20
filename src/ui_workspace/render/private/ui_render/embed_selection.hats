fn selection_info_at{n:nat}(list: !SelectList(n)):<> Option_vt(EmbeddedSelection) =
    case+ list of
    | SelectNil() => None_vt()
    | SelectCons(info, path, rest) => Some_vt(info)

fn selection_info(cache: !Cache):<> Option_vt(EmbeddedSelection) =
    selection_info_at(cache.selections)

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
fun selection_remove_at{n:nat} .<n>. (list: &SelectList(n) >> [m:nat] SelectList(m)):<1> void =
    case+ list of
    | SelectNil() => ()
    | @SelectCons{k}(_, path, rest) => let
            val tail = rest
            val () = buf_free(path)
            val () = free@{k}{0}(list)
            val () = list := tail
        in
            selection_remove_at(list)
        end

implement cache_clear_embed_selection(cache) = selection_remove_at(cache.selections)

fn selection_same(a: EmbeddedSelection, b: EmbeddedSelection):<1> bool =
    a.parent = b.parent
        andalso ieq(a.parentVersion, b.parentVersion)
        andalso ieq(a.node, b.node)
        andalso a.child = b.child
        andalso ieq(a.childVersion, b.childVersion)
        andalso embedded_source_equal(a.source, b.source)

fn selection_install(
    cache: &Cache >> _,
    info: EmbeddedSelection,
    path: !Buf,
    extend: Toggle
):<1> bool = let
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
            | Some_vt(previous) =>
                case+ extend of
                | On() => previous.anchor
                | Off() => info.anchor

        val () = updated.anchor := anchor
        val () = updated.dragged := is_on(extend)
        var copy: Buf = buf_make(buf_len(path))
        val () = buffer_append_all(copy, path)
        val () = cache_clear_embed_selection(cache)
        val () = cache.selections := SelectCons(updated, copy, cache.selections)
        val () = selection_info_dispose(old)
    in
        true
    end else let
        val () = selection_info_dispose(old)
    in
        false
    end
end

(* The node a click picks: the one under it, or with extend on the node the selection
   already holds, when that is a node of this parent. *)
fn selection_node{nD1,tD1:nat}(
    cache: !Cache,
    parent: !DocOf(nD1, tD1),
    fallback: int,
    extend: Toggle
):<1> NodeIxRead(nD1) = let
    val nn = doc_node_count(parent)
in
    if is_off(extend) then
        node_ix(nn, fallback)
    else
        case+ selection_info(cache) of
        | ~None_vt() => node_ix(nn, ~1)
        | ~Some_vt(info) =>
            if info.parent = doc_identity(parent)
                andalso ieq(info.parentVersion, doc_parse_generation(parent))
            then
                node_ix(nn, info.node)
            else
                node_ix(nn, ~1)
end

(* An embed box as clicks see it: the text starts at y, the child document is cached at width and
   laid out at textw. *)
typedef EmbedHitBoxAt(l:int) = @{
    level = int(l),
    x = BoxXAt(l - 1),
    y = WindowY,
    width = PxPos,
    textw = PxPos,
    scroll = DocYD,
    lh = PxSumNat
}

typedef EmbedHitBox = [l:pos | l <= EMBED_LEVEL_MAX] EmbedHitBoxAt(l)

(* level: that of the document shown in the box, one more than that of the document it is in. *)
fn embed_hit_box_of{l:pos}(
    level: int(l),
    box: EmbedBoxAt(l - 1),
    scroll: DocYD,
    lh: PxSumNat
):<> EmbedHitBoxAt(l) =
    @{
        level = level,
        x = box.x,
        y = box.contenty,
        width = box.colw,
        textw = box.textw,
        scroll = scroll,
        lh = lh
    }

#include "ui_workspace/render/private/ui_render/embed_navigation.hats"

fn select_child{nD1,tD1,nD2,tD2:nat}(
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
):<1> bool = let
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
    val scroll = doc_line_top(child, doc_line_of(child, target.start))
    val content_h = embedded_target_height(child, target, box.lh)
    val hit_y = min(box.y + (content_h - 1), max(box.y, y))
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
    val offset = min(target.finish, max(target.start, raw))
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

fn select_path{nD1,tD1:nat}(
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
):<1> bool = let
    val outer = doc_embed_level(parent)
in
    case+ embed_open(f, cache, path, outer) of
    | ~EmbedOpened(child, stamp) => let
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
    | ~EmbedShut() => false
end

(* The box the text of embed node nx is hit in: its parent, a tab's page, drawn from top
   (scrolled by scroll) in a pane at ox, width wide. *)
fn embed_hit_box{nD1,tD1:nat}{nx:nat | nx < nD1}(
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    nx: int(nx),
    ox: PxSumNat,
    width: Px,
    top: WindowY,
    scroll: DocYD,
    lh: PxSumNat
):<1> EmbedHitBoxAt(1) =
    embed_hit_box_of(
        1,
        embed_box{..}{0}(
            f,
            r,
            parent,
            nx,
            ox,
            width,
            doc_text_colx(f, r, parent, ox, width),
            docpx_window(top, doc_node_top_at(parent, nx), scroll),
            docpx_height(doc_node_extent_at(parent, nx)),
            lh
        ),
        scroll,
        lh
    )

(* The link under (x, y) inside the embedded document child (its own embeds searched too). *)
fn embed_child_link{nD1,tD1,nD2,tD2:nat}{nx:nat | nx < nD1}(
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
):<1> EmbedLinkHit = let
    val scope = embed_scope(parent, node)
    val height = prepare_embed_hit_view(f, r, child, path, anchor, scope, box, vault, cache)
    val target = embedded_target(child, scope, anchor)
in
    embed_link_hit(f, r, child, path, target, box, x, y, vault, cache, scratch)
end

(* The link under (x, y) in the note at path the embed node shows, taken from the embed cache
   and given back; none when the note is not there or nested too deep. *)
fn embed_path_link{nD1,tD1:nat}{nx:nat | nx < nD1}(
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
):<1> EmbedLinkHit = let
    val outer = doc_embed_level(parent)
in
    case+ embed_open(f, cache, path, outer) of
    | ~EmbedOpened(child, stamp) => let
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
    | ~EmbedShut() => link_hit_none()
end

(* The link drawn under (x, y) inside the embed node nx of parent, parent drawn from top
   (scrolled by scroll) in a pane at ox, width wide: the hover finds a link in an embed the way
   a click does (embed_link_hit). *)
fn embed_point_link{nD1,tD1:nat}{nx:nat | nx < nD1}(
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    nx: int(nx),
    x: int,
    y: int,
    ox: PxSumNat,
    width: Px,
    top: WindowY,
    scroll: DocYD,
    lh: PxSumNat,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
):<1> EmbedLinkHit = let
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

fn select_document{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    x: int,
    y: int,
    ox: PxSumNat,
    width: Px,
    scroll: DocYD,
    lh: PxSumNat,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    extend: Toggle
):<1> bool = let
    val hit = (
        case+ node_covering(parent, y, UI_TOPBAR_HEIGHT, scroll) of
          ~Some_vt(x) => x
        | ~None_vt() => ~1
    )
in
    case+ selection_node(cache, parent, hit, extend) of
    | @{found = false, at = _} => false
    | @{found = true, at = nx} =>
        if not(is_kind(doc_node_kind_at(parent, nx), KEmbed)) then
            false
        else let
            val box = embed_hit_box(f, r, parent, nx, ox, width, UI_TOPBAR_HEIGHT, scroll, lh)
            val (shown, relative, full, anchor) = resolve_embed_paths(parent, nx, vault, cache)
            val selected =
                if igt(buf_len(shown), 0) then
                    select_path(
                        f,
                        r,
                        parent,
                        nx,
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

(* The tab index names (nothing past the end). *)
fun select_tab{n,i:nat} .<n>. (
    f: !Font,
    r: !Rend,
    tabs: !TabList(n),
    index: int(i),
    x: int,
    y: int,
    ox: PxSumNat,
    width: Px,
    lh: PxSumNat,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    extend: Toggle
):<1> bool =
    case+ tabs of
    | TNil() => false
    | TCons(doc, path, title, scroll, rest) =>
        if index = 0 then
            select_document(f, r, doc, x, y, ox, width, scroll, lh, vault, cache, scratch, extend)
        else
            select_tab(f, r, rest, index - 1, x, y, ox, width, lh, vault, cache, scratch, extend)

implement tabs_embed_select(
    f,
    r,
    tabs,
    index,
    x,
    y,
    ox,
    width,
    lh,
    vault,
    cache,
    scratch,
    extend
) = let
    val i = tab_ix(index)
in
    if i < 0 then
        false
    else
        select_tab(
            f,
            r,
            tabs,
            i,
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
end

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
            orelse not(cache_source_active(cache, info.source))
        then
            ()
        else
            visual_draw_band(
                f,
                r,
                child,
                min(info.anchor, info.caret),
                max(info.anchor, info.caret),
                @{x = colx, y = oy, scroll = scroll, h = ph},
                0,
                lh,
                col_sel(),
                scratch
            )

fn copy_projected{nD1,tD1:nat}(
    child: !DocOf(nD1, tD1),
    info: EmbeddedSelection,
    destination: &Buf >> _
):<1> bool =
    if info.child <> doc_identity(child) orelse ine(info.childVersion, doc_parse_generation(child))
    then
        false
    else let
        var notes: WorkReports
        val rows = visual_projection_make(child, info.view, notes)
        val () = work_reports_print(notes)
        val+ VisualRows(text, map, lines, data, n, key, plans) = rows
        val @{found = ok_a, at = a} = visual_rows_offset(rows, min(info.anchor, info.caret))
        val @{found = ok_b, at = b} = visual_rows_offset(rows, max(info.anchor, info.caret))
        val () = buffer_clear(destination)
        val copied = (
            if ok_a andalso ok_b andalso a < b then (
                buffer_append_range_of(destination, text, a, b - a);
                true
            ) else
                false
        ): bool
        val () = visual_rows_dispose(rows)
    in
        copied
    end

fun copy_document{n:nat} .<n>. (
    list: !EmbedList(n),
    path: !Buf,
    info: EmbeddedSelection,
    current: EmbedSourceStamp,
    destination: &Buf >> _
):<1> bool =
    case+ list of
    | EmbedNil() => false
    | EmbedCons(saved, stamp, doc, w, h, rest) =>
        if buffer_equal_from(path, saved, 0) then
            if embedded_source_equal(stamp, info.source)
                andalso embedded_source_equal(stamp, current)
            then
                copy_projected(doc, info, destination)
            else
                false
        else
            copy_document(rest, path, info, current, destination)

fn selection_path_at{n:nat}(
    list: !SelectList(n),
    destination: &Buf >> _
):<1> Option_vt(EmbeddedSelection) =
    case+ list of
    | SelectNil() => None_vt()
    | SelectCons(info, path, rest) => let
            val () = buffer_append_all(destination, path)
        in
            Some_vt(info)
        end

fn selection_path(cache: !Cache, destination: &Buf >> _):<1> Option_vt(EmbeddedSelection) =
    selection_path_at(cache.selections, destination)

fn copy_selected(cache: &Cache >> _, destination: &Buf >> _):<1> bool = let
    var path: Buf = buf_make(0)
    val selection = selection_path(cache, path)
    val copied: bool =
        case+ selection of
        | ~None_vt() => false
        | ~Some_vt(info) => let
                val current = memo_stamp(cache, path)
            in
                copy_document(cache.embeds, path, info, current, destination)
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
