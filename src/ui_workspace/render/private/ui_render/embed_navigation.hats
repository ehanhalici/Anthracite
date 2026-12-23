fn prepare_embed_hit_view{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    child: !DocOf(nD1, tD1),
    path: !Buf,
    anchor: !Buf,
    scope: EmbedScope,
    box: EmbedHitBox,
    vault: !Buf,
    cache: &Cache >> _
):<1> EmbedViewHeight = let
    val target = embedded_target(child, scope, anchor)
    val () = doc_set_view_range(child, target.start, target.finish)
    val restored: bool =
        if font_text_active(f) then
            cache_view_restore(f, child, cache, path, box.textw)
        else
            false
in
    if restored then
        doc_layout_cache_extent(child)
    else
        prepare_embedded_view(f, child, cache, r, vault, path, box.lh, box.textw, scope, anchor)
end

fn link_hit_none():<> EmbedLinkHit =
    @{
        child = the_null_ptr,
        version = 0,
        node = ~1,
        source = embedded_source_absent(),
        left = 0,
        right = 0,
        top = 0
    }

fn link_hit_record{nD1,tD1:nat}(
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    node: Nat,
    cache: &Cache >> _
):<1> EmbedLinkHit =
    @{
        child = doc_identity(doc),
        version = doc_parse_generation(doc),
        node = node,
        source = memo_stamp(cache, path),
        left = 0,
        right = 0,
        top = 0
    }

(* The link drawn under the point in doc, with its span on the point's row. *)
fn link_hit_drawn{nD1,tD1:nat}(
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    under: LinkUnder(nD1),
    cache: &Cache >> _
):<1> EmbedLinkHit =
    if under.node < 0 then
        link_hit_none()
    else
        @{
            child = doc_identity(doc),
            version = doc_parse_generation(doc),
            node = under.node,
            source = memo_stamp(cache, path),
            left = under.left,
            right = under.right,
            top = under.top
        }

fn prefer_nested_link{nD1,tD1:nat}(
    hit: EmbedLinkHit,
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    node: Nat,
    cache: &Cache >> _
):<1> EmbedLinkHit =
    if hit.node >= 0 then
        hit
    else
        link_hit_record(doc, path, node, cache)

(* What a click meets in one embed level: the embed node it falls on (node >= 0: the walk goes
   into that embed), or the hit itself (node = ~1). *)
typedef EmbedProbe(n:int) = [k:int | ~1 <= k; k < n] @{
    node = int(k),
    hit = EmbedLinkHit,
    scroll = DocYD
}

fn embed_probe_hit(
    hit: EmbedLinkHit,
    scroll: DocYD
):<> @{node = int(~1), hit = EmbedLinkHit, scroll = DocYD} =
    @{node = ~1, hit = hit, scroll = scroll}

fn embed_link_inline{nD1,tD1:nat}(
    f: !Font,
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    box: EmbedHitBox,
    x: CaretX,
    y: PointY,
    scroll: DocYD,
    cache: &Cache >> _,
    scratch: &Buf >> _
):<1> EmbedLinkHit = let
    val under = link_under(f, doc, x, y, embed_text_x(f, box.x), box.y, scroll, box.lh, scratch)
in
    link_hit_drawn(doc, path, under, cache)
end

fn embed_link_probe{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    target: EmbedTarget(tD1),
    box: EmbedHitBox,
    x: CaretX,
    y: PointY,
    cache: &Cache >> _,
    scratch: &Buf >> _
):<1> EmbedProbe(nD1) =
    if not(target.found) then
        embed_probe_hit(link_hit_none(), 0LL)
    else let
        val scroll = doc_line_top(doc, doc_line_of(doc, target.start))
        val height = embedded_target_height(doc, target, box.lh)
        val inside =
            x >= box.x
                andalso x < box.x + box.width
                andalso y >= box.y
                andalso y <= box.y + (height - 1)
    in
        if not(inside) then
            embed_probe_hit(link_hit_none(), scroll)
        else
            case+ node_covering(doc, y, box.y, scroll) of
            | ~Some_vt(nx) =>
                if is_kind(doc_node_kind_at(doc, nx), KEmbed)
                    andalso embed_frame_holds{..}{..}{EMBED_LEVEL_MAX}(
                        f,
                        r,
                        doc,
                        nx,
                        box.x,
                        box.width,
                        embed_text_x(f, box.x),
                        x
                    )
                then
                    @{node = nx, hit = link_hit_none(), scroll = scroll}
                else
                    embed_probe_hit(
                        embed_link_inline(f, doc, path, box, x, y, scroll, cache, scratch),
                        scroll
                    )
            | ~None_vt() => embed_probe_hit(
                    embed_link_inline(f, doc, path, box, x, y, scroll, cache, scratch),
                    scroll
                )
    end

(* The box an embed's own text is hit in, inside its parent's box. *)
fn embed_child_box{nD1,tD1:nat}{nx:nat | nx < nD1}{l:pos | l < EMBED_LEVEL_MAX}(
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    node: int(nx),
    box: EmbedHitBoxAt(l),
    scroll: DocYD
):<1> EmbedHitBoxAt(l + 1) =
    embed_hit_box_of(
        box.level + 1,
        embed_box{..}{..}{l}(
            f,
            r,
            parent,
            node,
            box.x,
            box.width,
            embed_text_x(f, box.x),
            docpx_window(box.y, doc_node_top_at(parent, node), scroll),
            docpx_height(doc_node_extent_at(parent, node)),
            box.lh
        ),
        scroll,
        box.lh
    )

(* The embedded document laid out for the hit; the part of it the embed shows. *)
fn embed_child_target{nD1,tD1,nD2,tD2:nat}{nx:nat | nx < nD1}(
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
):<1> EmbedTarget(tD2) = let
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
          PxNat,
          PxSumNat,
          Buf,
          Buf,
          Buf,
          Buf,
          Nat,
          EmbedHeld(k)
      )

(* The hit a level gives when the levels inside it gave none: the embed node it holds. *)
fn embed_held_prefer{k:nat}{nT,tT:nat}(
    held: !EmbedHeld(k),
    top: !DocOf(nT, tT),
    top_path: !Buf,
    hit: EmbedLinkHit,
    node: Nat,
    cache: &Cache >> _
):<1> EmbedLinkHit =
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
):<1> EmbedLinkHit =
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
fun embed_link_walk{k:nat}{nT,tT,nC,tC:nat}{l:pos | l <= MAX_EMBED_DEPTH} .<MAX_EMBED_DEPTH-l>. (
    level: int(l),
    f: !Font,
    r: !Rend,
    top: !DocOf(nT, tT),
    top_path: !Buf,
    held: EmbedHeld(k),
    cur: DocOf(nC, tC),
    stamp: EmbedSourceStamp,
    width: PxNat,
    lh: PxSumNat,
    path: Buf,
    relative: Buf,
    full: Buf,
    anchor: Buf,
    pnode: Nat,
    target: EmbedTarget(tC),
    box: EmbedHitBoxAt(l),
    x: CaretX,
    y: PointY,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
):<1> EmbedLinkHit = let
    val probe = embed_link_probe(f, r, cur, path, target, box, x, y, cache, scratch)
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
    in
        case+ embed_open(f, cache, cpath, level) of
        | ~EmbedOpened(child, cstamp) => let
                val clevel = level + 1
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
            end
        | ~EmbedShut() => let
                (* the node opens no deeper level: it is the hit, and the levels held go back *)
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

(* The link under a click in doc, the embedded document the click selects in: the innermost
   embed the click falls in is searched; a link in its text is the hit, else the embed node
   holding it. Levels past MAX_EMBED_DEPTH are not opened. *)
fn embed_link_hit{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    doc: !DocOf(nD1, tD1),
    path: !Buf,
    target: EmbedTarget(tD1),
    box: EmbedHitBox,
    x: CaretX,
    y: PointY,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
):<1> EmbedLinkHit = let
    val probe = embed_link_probe(f, r, doc, path, target, box, x, y, cache, scratch)
in
    if probe.node < 0 then
        probe.hit
    else let
        val node = probe.node
        val (cpath, crel, cfull, canchor) = resolve_embed_paths(doc, node, vault, cache)
        val outer = box.level
    in
        case+ embed_open(f, cache, cpath, outer) of
        | ~EmbedOpened(child, cstamp) => let
                val clevel = outer + 1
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
            end
        | ~EmbedShut() => let
                val () = release_embed_paths(cpath, crel, cfull, canchor)
            in
                link_hit_record(doc, path, node, cache)
            end
    end
end

fn link_path_prefix(path: !Buf, token: string):<1> bool =
    case+ strlen_of(token) of
    | ~StrlenFits(length) => buf_len(path) >= length andalso buf_has_str_at(path, 0, token)
    | ~StrlenTooLong() => false

fn embed_external_path(path: !Buf):<1> bool =
    link_path_prefix(path, "http://")
        orelse link_path_prefix(path, "https://")
        orelse link_path_prefix(path, "mailto:")
        orelse link_path_prefix(path, "ftp://")

(* The link under the click, found in the cached embed it was recorded in: its path, its
   source stamp, the link's target and anchor as that document writes them. *)
datavtype EmbedLinkFound =
    EmbedLinkFound of (Buf, EmbedSourceStamp, Buf, Buf)

fun embed_link_find{n:nat} .<n>. (
    list: !EmbedList(n),
    hit: EmbedLinkHit
):<1> Option_vt(EmbedLinkFound) =
    case+ list of
    | EmbedNil() => None_vt()
    | EmbedCons(p, s, d, w, h, rest) =>
        if doc_identity(d) <> hit.child then
            embed_link_find(rest, hit)
        else if doc_parse_generation(d) <> hit.version
            orelse not(embedded_source_equal(s, hit.source))
        then
            None_vt()
        else (
            case+ node_ix(doc_node_count(d), hit.node) of
            | @{found = false, at = _} => None_vt()
            | @{found = true, at = k} => let
                    var relative: Buf = buf_make(0)
                    val () = take_path(d, k, relative)
                    var target_anchor: Buf = buf_make(0)
                    val () = take_anchor(d, k, target_anchor)
                in
                    Some_vt(EmbedLinkFound(view_path_copy(p), s, relative, target_anchor))
                end
        )

(* Where the link goes: path (and anchor) become the note it names, resolved by the shell's
   answer; None while that answer is a request. *)
fn embed_link_finish(
    cache: &Cache >> _,
    current: !Buf,
    relative: !Buf,
    vault: !Buf,
    path: &Buf >> Buf
):<1> EmbedNavigationKind = let
    val () = buffer_clear(path)
    val external = embed_external_path(relative)
    val length = buf_len(relative)
in
    if external then let
        val () = buffer_append_range_of(path, relative, 0, length)
    in
        EmbedNavigationExternal()
    end else if length = 0 then let
        val () = buffer_append_all(path, current)
    in
        EmbedNavigationFile()
    end else let
        var full: Buf = buf_make(0)
        val kind = (
            case+ memo_resolve(cache, vault, relative, full) of
            | MemoLinkAsked() => EmbedNavigationNone()
            | MemoLinkTold() =>
                (* a link that may not be used resolves to no path: it leads nowhere *)
                if buf_len(full) > 0 then let
                    val () = with_md(full, path)
                in
                    EmbedNavigationFile()
                end else
                    EmbedNavigationNone()
            | MemoLinkUntold() => let
                    val () = buffer_append_all(path, relative)
                in
                    EmbedNavigationUntold()
                end
        ): EmbedNavigationKind
        val () = buf_free(full)
    in
        kind
    end
end

(* The cell's source is the one the click recorded: the link goes where its target says. *)
fn embed_link_leave(
    cache: &Cache >> _,
    cell: !Buf,
    relative: !Buf,
    target_anchor: !Buf,
    vault: !Buf,
    path: &Buf >> Buf,
    anchor: &Buf >> Buf
):<1> EmbedNavigationKind = let
    val () = buffer_clear(anchor)
    val () = buffer_append_all(anchor, target_anchor)
in
    embed_link_finish(cache, cell, relative, vault, path)
end

fn embed_link_complete(
    cache: &Cache >> _,
    found: EmbedLinkFound,
    vault: !Buf,
    path: &Buf >> Buf,
    anchor: &Buf >> Buf
):<1> EmbedNavigationKind =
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

fn embed_link_resolve(
    cache: &Cache >> _,
    hit: EmbedLinkHit,
    vault: !Buf,
    path: &Buf >> Buf,
    anchor: &Buf >> Buf
):<1> EmbedNavigationKind = let
    val found = embed_link_find(cache.embeds, hit)
in
    case+ found of
    | ~None_vt() => EmbedNavigationNone()
    | ~Some_vt(link) => embed_link_complete(cache, link, vault, path, anchor)
end
