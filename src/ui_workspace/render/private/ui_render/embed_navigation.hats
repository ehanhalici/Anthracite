fun prepare_embed_hit_view{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    child: !DocOf(nD1, tD1),
    path: !Buf,
    anchor: !Buf,
    scope: EmbedScope,
    box: EmbedHitBox,
    vault: !Buf,
    cache: &Cache >> _
): int = let
    val target = embedded_target(child, scope, anchor)
    val () = doc_set_view_range(child, target.start, target.finish)
    val restored: bool =
        if font_text_active(f) then
            cache_view_restore(f, child, cache, path, embed_text_width(f, r, box.width))
        else
            false
in
    if restored then
        doc_layout_cache_height(child)
    else
        prepare_embedded_view(
            f,
            child,
            cache,
            r,
            vault,
            path,
            box.lh,
            embed_text_width(f, r, box.width),
            scope,
            anchor
        )
end

fun inline_link_node{nD1,tD1:nat}{i:nat | i <= nD1} .<nD1-i>. (
    count: int(nD1),
    doc: !DocOf(nD1, tD1),
    offset: int,
    index: int(i),
    best: int
): int =
    if index >= count then
        best
    else let
        val kind = doc_node_kind_at(doc, index)
        val inside =
            ile(doc_node_start_at(doc, index), offset)
                andalso ilt(offset, doc_node_end_at(doc, index))
        val link = is_kind(kind, KWiki) orelse is_kind(kind, KLink)
        val smaller = (
            case+ node_ix(count, best) of
            | @{found = false, at = _} => true
            | @{found = true, at = b} => ile(
                    isub(doc_node_end_at(doc, index), doc_node_start_at(doc, index)),
                    isub(doc_node_end_at(doc, b), doc_node_start_at(doc, b))
                )
        )
        val next =
            if inside andalso link andalso smaller then
                index
            else
                best
    in
        inline_link_node(count, doc, offset, index + 1, next)
    end

fun link_hit_none(): EmbedLinkHit =
    @{child = the_null_ptr, version = 0, node = ~1, source = embedded_source_absent()}

fun link_hit_record{nD1,tD1:nat}(
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    node: int,
    cache: &Cache >> _
): EmbedLinkHit =
    if ilt(node, 0) then
        link_hit_none()
    else
        @{
            child = doc_identity(doc),
            version = doc_parse_generation(doc),
            node = node,
            source = memo_stamp(cache, path)
        }

fun prefer_nested_link{nD1,tD1:nat}(
    hit: EmbedLinkHit,
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    node: int,
    cache: &Cache >> _
): EmbedLinkHit =
    if ige(hit.node, 0) then
        hit
    else
        link_hit_record(doc, path, node, cache)

(* fuel counts embed nesting levels (at most MAX_EMBED_DEPTH + 1): a natural counter. *)
fun embed_link_hit{nD1,tD1:nat}{n:nat} .<n,1>. (
    fuel: int(n),
    f: !Font,
    r: !Rend,
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    target: AnchorTarget,
    box: EmbedHitBox,
    x: int,
    y: int,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): EmbedLinkHit =
    if fuel = 0 then
        link_hit_none()
    else if not(target.found) then
        link_hit_none()
    else let
        val scroll = doc_line_y(doc, doc_line_of(doc, target.start))
        val height = embedded_target_height(doc, target, box.lh)
        val inside =
            ige(x, box.x)
                andalso ilt(x, iadd(box.x, box.width))
                andalso ige(y, box.y)
                andalso ilt(y, iadd(box.y, height))
        val node =
            if inside then (
                case+ node_covering(doc, y, box.y, scroll) of
                  ~Some_vt(x) => x
                | ~None_vt() => ~1
            ) else
                ~1
        val count = doc_node_count(doc)
    in
        if not(inside) then
            link_hit_none()
        else (
            case+ node_ix(count, node) of
            | @{found = true, at = nx} =>
                if is_kind(doc_node_kind_at(doc, nx), KEmbed) then
                    embed_link_descend(
                        fuel,
                        f,
                        r,
                        doc,
                        path,
                        nx,
                        box,
                        x,
                        y,
                        scroll,
                        vault,
                        cache,
                        scratch
                    )
                else let
                    val offset = visual_click_source(
                        f,
                        doc,
                        x,
                        y,
                        editor_colx(f, r, box.x, box.width),
                        box.y,
                        scroll,
                        box.lh,
                        scratch
                    )
                in
                    link_hit_record(doc, path, inline_link_node(count, doc, offset, 0, ~1), cache)
                end
            | @{found = false, at = _} => let
                    val offset = visual_click_source(
                        f,
                        doc,
                        x,
                        y,
                        editor_colx(f, r, box.x, box.width),
                        box.y,
                        scroll,
                        box.lh,
                        scratch
                    )
                in
                    link_hit_record(doc, path, inline_link_node(count, doc, offset, 0, ~1), cache)
                end
        )
    end
and embed_link_descend{nD1,tD1:nat}{n:pos}{nx:nat | nx < nD1} .<n,0>. (
    fuel: int(n),
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    parent_path: !Buf,
    node: int(nx),
    box: EmbedHitBox,
    x: int,
    y: int,
    scroll: int,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): EmbedLinkHit = let
    val (path, relative, full, anchor) = resolve_embed_paths(parent, node, vault, cache)
    val stamp = memo_stamp_when(igt(buf_len(path), 0), cache, path)
    val level = iadd(doc_embed_level(parent), 1)
    var nested: EmbedLinkHit = link_hit_none()
    val () =
        if not(stamp.exists) orelse igt(level, MAX_EMBED_DEPTH) then
            ()
        else let
            val (child, loaded) = obtain_embed_doc(cache, path, buf_cstr(path), stamp, level)
            val () =
                if loaded then
                    nested := embed_link_child(
                        fuel - 1,
                        f,
                        r,
                        parent,
                        node,
                        child,
                        path,
                        anchor,
                        box,
                        x,
                        y,
                        scroll,
                        vault,
                        cache,
                        scratch
                    )
                else
                    ()
            val () =
                if loaded then
                    save_embed_cache(cache, path, stamp, child, box.width, box.lh)
                else
                    doc_free(child)
        in
            ()
        end
    val () = release_embed_paths(path, relative, full, anchor)
in
    prefer_nested_link(nested, parent, parent_path, node, cache)
end
and embed_link_child{nD1,tD1,nD2,tD2:nat}{n:nat}{nx:nat | nx < nD1} .<n,2>. (
    fuel: int(n),
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    node: int(nx),
    child: !DocOf(nD2, tD2),
    path: !Buf,
    anchor: !Buf,
    box: EmbedHitBox,
    x: int,
    y: int,
    scroll: int,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): EmbedLinkHit = let
    val depth = doc_node_depth_at(parent, node)
    val nested: EmbedHitBox = @{
        x = iadd(editor_colx(f, r, box.x, box.width), imul(depth, 20)),
        y = isub(iadd(box.y, doc_node_y_at(parent, node)), scroll),
        width = imax(1, isub(doc_visual_width(parent), imul(depth, 20))),
        scroll = scroll,
        lh = box.lh
    }
    val height = prepare_embed_hit_view(
        f,
        r,
        child,
        path,
        anchor,
        embed_scope(parent, node),
        nested,
        vault,
        cache
    )
    val target = embedded_target(child, embed_scope(parent, node), anchor)
in
    embed_link_hit(fuel, f, r, child, path, target, nested, x, y, vault, cache, scratch)
end

fun link_path_prefix(path: !Buf, token: string): bool = let
    val length = c_strlen(token)
in
    ige(buf_len(path), length) andalso buf_has_str_at(path, 0, token, false)
end

fun embed_external_path(path: !Buf): bool =
    link_path_prefix(path, "http://")
        orelse link_path_prefix(path, "https://")
        orelse link_path_prefix(path, "mailto:")
        orelse link_path_prefix(path, "ftp://")

(* The link under the click, found in the cached embed it was recorded in: its path, its
   source stamp, the link's target and anchor as that document writes them. *)
datavtype EmbedLinkFound =
    EmbedLinkFound of (Buf, EmbedSourceStamp, Buf, Buf)

fun embed_link_find{n:nat} .<n>. (
    cache: !CacheList(n),
    hit: EmbedLinkHit
): Option_vt(EmbedLinkFound) =
    case+ cache of
    | CNil() => None_vt()
    | CWork(s, pins, rest) => embed_link_find(rest, hit)
    | CSelection(s, p, rest) => embed_link_find(rest, hit)
    | CMemo(m, rest) => embed_link_find(rest, hit)
    | CCons(p, t, w, h, rest) => embed_link_find(rest, hit)
    | CView(p, s, state, rest) => embed_link_find(rest, hit)
    | CEmbed(p, s, d, w, h, rest) =>
        if doc_identity(d) <> hit.child then
            embed_link_find(rest, hit)
        else if ine(doc_parse_generation(d), hit.version)
            orelse not(embedded_source_equal(s, hit.source))
        then
            None_vt()
        else let
            var relative: Buf = buf_make(0)
            val () = take_path(d, hit.node, relative)
            var target_anchor: Buf = buf_make(0)
            val () = take_anchor(d, hit.node, target_anchor)
        in
            Some_vt(EmbedLinkFound(view_path_copy(p), s, relative, target_anchor))
        end

(* Where the link goes: path (and anchor) become the note it names, resolved by the shell's
   answer; None while that answer is a request. *)
fun embed_link_finish(
    cache: &Cache >> _,
    current: !Buf,
    relative: !Buf,
    vault: !Buf,
    path: &Buf >> Buf
): EmbedNavigationKind = let
    val () = buffer_clear(path)
    val external = embed_external_path(relative)
    val length = buf_len(relative)
in
    if external then let
        val () = buffer_append_range(path, relative, 0, length)
    in
        EmbedNavigationExternal()
    end else if ieq(length, 0) then let
        val () = buffer_append_range(path, current, 0, buf_len(current))
    in
        EmbedNavigationFile()
    end else let
        var full: Buf = buf_make(0)
        val known = memo_resolve(cache, vault, relative, full)
        (* a link that may not be used resolves to no path: it leads nowhere *)
        val named = igt(buf_len(full), 0)
        val usable = known andalso named
        val () = if usable then with_md(full, path) else ()
        val () = buf_free(full)
    in
        if usable then
            EmbedNavigationFile()
        else
            EmbedNavigationNone()
    end
end

(* The cell's source is the one the click recorded: the link goes where its target says. *)
fun embed_link_leave(
    same: bool,
    cache: &Cache >> _,
    cell: !Buf,
    relative: !Buf,
    target_anchor: !Buf,
    vault: !Buf,
    path: &Buf >> Buf,
    anchor: &Buf >> Buf
): EmbedNavigationKind =
    if not(same) then
        EmbedNavigationNone()
    else let
        val () = buffer_clear(anchor)
        val () = buffer_append_range(anchor, target_anchor, 0, buf_len(target_anchor))
    in
        embed_link_finish(cache, cell, relative, vault, path)
    end

fun embed_link_complete(
    cache: &Cache >> _,
    found: EmbedLinkFound,
    vault: !Buf,
    path: &Buf >> Buf,
    anchor: &Buf >> Buf
): EmbedNavigationKind =
    case+ found of
    | ~EmbedLinkFound(cell, stamp, relative, target_anchor) => let
            val current = memo_stamp(cache, cell)
            val kind = embed_link_leave(
                embedded_source_equal(stamp, current),
                cache,
                cell,
                relative,
                target_anchor,
                vault,
                path,
                anchor
            )
            val () = buf_free(cell)
            val () = buf_free(relative)
            val () = buf_free(target_anchor)
        in
            kind
        end

fun embed_link_resolve(
    cache: &Cache >> _,
    hit: EmbedLinkHit,
    vault: !Buf,
    path: &Buf >> Buf,
    anchor: &Buf >> Buf
): EmbedNavigationKind = let
    val found = embed_link_find(cache, hit)
in
    case+ found of
    | ~None_vt() => EmbedNavigationNone()
    | ~Some_vt(link) => embed_link_complete(cache, link, vault, path, anchor)
end
