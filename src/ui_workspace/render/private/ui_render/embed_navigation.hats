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
        prval () = doc_bounds(doc)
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

(* What a click meets in one embed level: the embed node it falls on (node >= 0: the walk goes
   into that embed), or the hit itself (node = ~1). *)
typedef EmbedProbe(n:int) = [k:int | ~1 <= k; k < n] @{
    node = int(k),
    hit = EmbedLinkHit,
    scroll = int
}

fun embed_probe_hit(
    hit: EmbedLinkHit,
    scroll: int
): @{node = int(~1), hit = EmbedLinkHit, scroll = int} = @{node = ~1, hit = hit, scroll = scroll}

fun embed_link_inline{nD1,tD1:nat}(
    f: !Font,
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    box: EmbedHitBox,
    x: int,
    y: int,
    scroll: int,
    cache: &Cache >> _,
    scratch: &Buf >> _
): EmbedLinkHit = let
    val offset =
        visual_click_source(f, doc, x, y, embed_text_x(f, box.x), box.y, scroll, box.lh, scratch)
in
    link_hit_record(doc, path, inline_link_node(doc_node_count(doc), doc, offset, 0, ~1), cache)
end

fun embed_link_probe{nD1,tD1:nat}(
    f: !Font,
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    target: AnchorTarget,
    box: EmbedHitBox,
    x: int,
    y: int,
    cache: &Cache >> _,
    scratch: &Buf >> _
): EmbedProbe(nD1) =
    if not(target.found) then
        embed_probe_hit(link_hit_none(), 0)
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
    in
        if not(inside) then
            embed_probe_hit(link_hit_none(), scroll)
        else (
            case+ node_ix(doc_node_count(doc), node) of
            | @{found = true, at = nx} =>
                if is_kind(doc_node_kind_at(doc, nx), KEmbed) then
                    @{node = nx, hit = link_hit_none(), scroll = scroll}
                else
                    embed_probe_hit(
                        embed_link_inline(f, doc, path, box, x, y, scroll, cache, scratch),
                        scroll
                    )
            | @{found = false, at = _} => embed_probe_hit(
                    embed_link_inline(f, doc, path, box, x, y, scroll, cache, scratch),
                    scroll
                )
        )
    end

(* The box an embed's own text is hit in, inside its parent's box. *)
fun embed_child_box{nD1,tD1:nat}{nx:nat | nx < nD1}(
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    node: int(nx),
    box: EmbedHitBox,
    scroll: int
): EmbedHitBox = let
    val indent = embed_box_indent(f, r, parent, node)
in
    @{
        x = iadd(embed_text_x(f, box.x), indent),
        y = isub(iadd(box.y, doc_node_y_at(parent, node)), scroll),
        width = imax(1, isub(doc_visual_width(parent), indent)),
        scroll = scroll,
        lh = box.lh
    }
end

(* The embedded document laid out for the hit; the part of it the embed shows. *)
fun embed_child_target{nD1,tD1,nD2,tD2:nat}{nx:nat | nx < nD1}(
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    node: int(nx),
    child: !DocOf(nD2, tD2),
    path: !Buf,
    anchor: !Buf,
    nested: EmbedHitBox,
    vault: !Buf,
    cache: &Cache >> _
): AnchorTarget = let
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
in
    embedded_target(child, embed_scope(parent, node), anchor)
end

(* The embeds a link hit has opened and still holds, innermost first: each level's document,
   its source stamp, the width and line height it is stored with, its four paths and the node
   that embeds it in the level outside. A held document stays out of the cache (its view busy)
   until the walk is over, as when each level waited for the levels inside it. *)
datavtype EmbedHeld(int) =
    | EmbedHeldNone(0)
    | {k:nat} EmbedHeldLevel(k + 1) of (
          Doc,
          EmbedSourceStamp,
          int,
          PxSumNat,
          Buf,
          Buf,
          Buf,
          Buf,
          int,
          EmbedHeld(k)
      )

(* The hit a level gives when the levels inside it gave none: the embed node it holds. *)
fun embed_held_prefer{k:nat}{nT,tT:nat}(
    held: !EmbedHeld(k),
    top: !DocOf(nT, tT),
    top_path: !Buf,
    hit: EmbedLinkHit,
    node: int,
    cache: &Cache >> _
): EmbedLinkHit =
    case+ held of
    | EmbedHeldNone() => prefer_nested_link(hit, top, top_path, node, cache)
    | @EmbedHeldLevel(d, s, w, h, p, rel, full, a, n, rest) => let
            val chosen = prefer_nested_link(hit, d, p, node, cache)
            prval () = fold@(held)
        in
            chosen
        end

(* The walk is over: from the innermost level out, each held document goes back to the cache,
   its paths are freed and the hit falls back to its embed node when nothing inside was hit. *)
fun embed_held_unwind{k:nat}{nT,tT:nat} .<k>. (
    held: EmbedHeld(k),
    top: !DocOf(nT, tT),
    top_path: !Buf,
    hit: EmbedLinkHit,
    cache: &Cache >> _
): EmbedLinkHit =
    case+ held of
    | ~EmbedHeldNone() => hit
    | ~EmbedHeldLevel(d, stamp, width, lh, path, relative, full, anchor, node, rest) => let
            val () = save_embed_cache(cache, path, stamp, d, width, lh)
            val () = release_embed_paths(path, relative, full, anchor)
            val next = embed_held_prefer(rest, top, top_path, hit, node, cache)
        in
            embed_held_unwind(rest, top, top_path, next, cache)
        end

(* One embed level inside the clicked one, at nesting level l: cur is held by the walk (with
   its stamp, stored size, paths and the node embedding it), held keeps the levels outside it.
   A deeper level is opened only while its nesting level stays <= MAX_EMBED_DEPTH. *)
fun embed_link_walk{k:nat}{nT,tT:nat}{l:pos | l <= MAX_EMBED_DEPTH} .<MAX_EMBED_DEPTH-l>. (
    level: int(l),
    f: !Font,
    r: !Rend,
    top: !DocOf(nT, tT),
    top_path: !Buf,
    held: EmbedHeld(k),
    cur: Doc,
    stamp: EmbedSourceStamp,
    width: int,
    lh: PxSumNat,
    path: Buf,
    relative: Buf,
    full: Buf,
    anchor: Buf,
    pnode: int,
    target: AnchorTarget,
    box: EmbedHitBox,
    x: int,
    y: int,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): EmbedLinkHit = let
    val probe = embed_link_probe(f, cur, path, target, box, x, y, cache, scratch)
in
    if probe.node < 0 then
        embed_held_unwind(
            EmbedHeldLevel(cur, stamp, width, lh, path, relative, full, anchor, pnode, held),
            top,
            top_path,
            probe.hit,
            cache
        )
    else let
        val node = probe.node
        val (cpath, crel, cfull, canchor) = resolve_embed_paths(cur, node, vault, cache)
        val cstamp = memo_stamp_named(cache, cpath)
        val clevel = level + 1
    in
        (* + is the typed or of two values already read: the depth fact reaches the deeper walk *)
        if not(cstamp.exists) + (clevel > MAX_EMBED_DEPTH) then let
            val () = release_embed_paths(cpath, crel, cfull, canchor)
            val hit = link_hit_record(cur, path, node, cache)
        in
            embed_held_unwind(
                EmbedHeldLevel(cur, stamp, width, lh, path, relative, full, anchor, pnode, held),
                top,
                top_path,
                hit,
                cache
            )
        end else let
            val (child, loaded) = obtain_embed_doc(cache, cpath, buf_cstr(cpath), cstamp, clevel)
        in
            if loaded then let
                val nested = embed_child_box(f, r, cur, node, box, probe.scroll)
                val ctarget =
                    embed_child_target(f, r, cur, node, child, cpath, canchor, nested, vault, cache)
            in
                embed_link_walk(
                    clevel,
                    f,
                    r,
                    top,
                    top_path,
                    EmbedHeldLevel(
                        cur,
                        stamp,
                        width,
                        lh,
                        path,
                        relative,
                        full,
                        anchor,
                        pnode,
                        held
                    ),
                    child,
                    cstamp,
                    box.width,
                    box.lh,
                    cpath,
                    crel,
                    cfull,
                    canchor,
                    node,
                    ctarget,
                    nested,
                    x,
                    y,
                    vault,
                    cache,
                    scratch
                )
            end else let
                val () = doc_free(child)
                val () = release_embed_paths(cpath, crel, cfull, canchor)
                val hit = link_hit_record(cur, path, node, cache)
            in
                embed_held_unwind(
                    EmbedHeldLevel(
                        cur,
                        stamp,
                        width,
                        lh,
                        path,
                        relative,
                        full,
                        anchor,
                        pnode,
                        held
                    ),
                    top,
                    top_path,
                    hit,
                    cache
                )
            end
        end
    end
end

(* The link under a click in doc, the embedded document the click selects in: the innermost
   embed the click falls in is searched; a link in its text is the hit, else the embed node
   holding it. Levels past MAX_EMBED_DEPTH are not opened. *)
fun embed_link_hit{nD1,tD1:nat}(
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
): EmbedLinkHit = let
    val probe = embed_link_probe(f, doc, path, target, box, x, y, cache, scratch)
in
    if probe.node < 0 then
        probe.hit
    else let
        val node = probe.node
        val (cpath, crel, cfull, canchor) = resolve_embed_paths(doc, node, vault, cache)
        val cstamp = memo_stamp_named(cache, cpath)
        val level = doc_embed_level(doc)
    in
        (* the child's level is level + 1: it is opened only while that stays <= MAX_EMBED_DEPTH *)
        if not(cstamp.exists) + (level >= MAX_EMBED_DEPTH) then let
            val () = release_embed_paths(cpath, crel, cfull, canchor)
        in
            link_hit_record(doc, path, node, cache)
        end else let
            val clevel = level + 1
            val (child, loaded) = obtain_embed_doc(cache, cpath, buf_cstr(cpath), cstamp, clevel)
        in
            if loaded then let
                val nested = embed_child_box(f, r, doc, node, box, probe.scroll)
                val ctarget =
                    embed_child_target(f, r, doc, node, child, cpath, canchor, nested, vault, cache)
            in
                embed_link_walk(
                    clevel,
                    f,
                    r,
                    doc,
                    path,
                    EmbedHeldNone(),
                    child,
                    cstamp,
                    box.width,
                    box.lh,
                    cpath,
                    crel,
                    cfull,
                    canchor,
                    node,
                    ctarget,
                    nested,
                    x,
                    y,
                    vault,
                    cache,
                    scratch
                )
            end else let
                val () = doc_free(child)
                val () = release_embed_paths(cpath, crel, cfull, canchor)
            in
                link_hit_record(doc, path, node, cache)
            end
        end
    end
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
    cache: &Cache >> _,
    cell: !Buf,
    relative: !Buf,
    target_anchor: !Buf,
    vault: !Buf,
    path: &Buf >> Buf,
    anchor: &Buf >> Buf
): EmbedNavigationKind = let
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
            val kind =
                if embedded_source_equal(stamp, current) then
                    embed_link_leave(cache, cell, relative, target_anchor, vault, path, anchor)
                else
                    EmbedNavigationNone()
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
