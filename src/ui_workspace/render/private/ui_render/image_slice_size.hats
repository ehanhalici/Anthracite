(* A block (image, embed, math) whose height or requested size is past its bound: what is drawn
   instead, logged once each time the bound height of node changes. *)
fun block_height_rejected(what: string, reason: string, node: int, height: int): void =
    println!("event=", what, " status=rejected reason=", reason, " node=", node, " height=", height)

fun image_slice_size{nD1,tD1:nat}{s:nat}{e:int | s <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e)
): ImageRequest = let
    prval () = doc_bounds(d)
    val [r:int] pipe = find_last_pipe(d, st, en)
    val parse_st = (if pipe >= 0 then pipe + 1 else st): [q:int | s <= q; q <= e] int(q)
in
    parse_image_size_str(d, parse_st, en)
end

(* The size the text of node i names; a node span that is not one of the text (span_in) names
   none. *)
fun image_node_text_size{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(k)
): ImageRequest = let
    val @{start = a, finish = b} =
        span_in(doc_text_len(d), doc_node_start_at(d, i), doc_node_end_at(d, i))
in
    if a >= 0 then
        image_slice_size(d, a, b)
    else
        image_request_none()
end

(* The end of [st, en) of the text before a closing "]" or ")". *)
fun trim_one_bracket{nD1,tD1:nat}{s:nat}{e:int | s <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e)
): [t:int | s <= t; t <= e] int(t) =
    if en <= st then
        en
    else let
        val b = doc_byte_at(d, en - 1)
    in
        if b = CHAR_RBRACKET orelse b = CHAR_RPAREN then
            en - 1
        else
            en
    end

(* The end of [st, en) of the text before its closing "]]", "]" or ")". *)
fun trim_brackets{nD1,tD1:nat}{s:nat}{e:int | s <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e)
): [t:int | s <= t; t <= e] int(t) =
    if en - st < 2 then
        trim_one_bracket(d, st, en)
    else if doc_byte_at(d, en - 1) = CHAR_RBRACKET andalso doc_byte_at(d, en - 2) = CHAR_RBRACKET
    then
        en - 2
    else
        trim_one_bracket(d, st, en)

(* A node span that is not one of the text (span_in) has no size. *)
fun image_node_size_fallback{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(k)
): ImageRequest = let
    val @{start = nst, finish = en} =
        span_in(doc_text_len(d), doc_node_start_at(d, i), doc_node_end_at(d, i))
in
    if nst < 0 then
        image_request_none()
    else let
        val nen = trim_brackets(d, nst, en)
        val pipe = find_last_pipe(d, nst, nen)
    in
        if pipe >= 0 then
            image_slice_size(d, pipe + 1, nen)
        else
            image_request_none()
    end
end

fun image_requested_size{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(k)
): ImageRequest = let
    val nn = doc_node_count(d)
    val ka = doc_find_child(d, i, KWikiAlias)
in
    case+ node_ix(nn, ka) of
    | @{found = true, at = xa} => image_node_text_size(d, xa)
    | @{found = false, at = _} => let
            val kt = doc_find_child(d, i, KText)
        in
            case+ node_ix(nn, kt) of
            | @{found = true, at = xt} => image_node_text_size(d, xt)
            | @{found = false, at = _} => image_node_size_fallback(d, i)
        end
end

fun calc_image_dw(iw: int, req_w: int, max_w: int): int = let
    val base_w = (
        if igt(req_w, 0) then
            req_w
        else if ile(iw, 0) then
            32
        else
            iw
    )
in
    imin(max_w, imax(base_w, 16))
end

fun calc_image_dh(ih: int, iw: int, req_h: int, dw: int): int =
    if igt(req_h, 0) then
        req_h
    else if ile(iw, 0) then
        32
    else
        imax(9, idiv(imul(ih, dw), iw))

(* An image's width, w, and height, h, as a box shows it. *)
typedef ImageBoxSize = @{
    w = int,
    h = int
}

(* An image dw wide and dh high as fit sizes it: as it is, unless the fit is the box's and the
   image is higher than the box may be; then most high and narrower by the same factor:
   dw most / dh, the proportion calc_image_dh takes of a height (dh is above most, so positive),
   here of the width. *)
fun image_box_size(dw: int, dh: int, fit: ImageFit): ImageBoxSize =
    case+ fit.to of
    | ImageFitToColumn() => @{w = dw, h = dh}
    | ImageFitToBox() => let
            val most = fit.most
        in
            if igt(dh, most) then
                @{w = calc_image_dh(dw, dh, 0, most), h = most}
            else
                @{w = dw, h = dh}
        end

fun bind_image_size{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(k),
    colw: int,
    fit: ImageFit,
    iw: int,
    ih: int
): int = let
    val req = image_requested_size(d, i)
    val dw = calc_image_dw(iw, req.w, colw)
    val column_h = calc_image_dh(ih, iw, req.h, dw)
    val boxed = image_box_size(dw, column_h, fit)
    val dh = boxed.h
    val old_h = doc_node_height_at(d, i)
    val changed = ine(old_h, dh)
    val () = if changed then doc_bump_ver(d) else ()
    val () =
        if changed andalso req.over > 0 then
            block_height_rejected("image_size", "requested_over_px_max", i, dh)
        else
            ()
    val () = doc_set_at(d, i, NF_HEIGHT, dh)
    val () = doc_set_at(d, i, NF_AUX, dh)
in
    column_h
end

fun bind_image_height{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(k),
    c: &Cache >> _,
    r: !Rend,
    shown: !Buf,
    colw: int
): void = let
    var iw: int = 0
    var ih: int = 0
    val () = (* only the size is read here: a failed load is logged by load_tex and the draw site shows the placeholder *)
        seen_uint(ensure_tex(c, shown, r, iw, ih))
in
    (* an image not read yet (a negative size) keeps the height it had *)
    if ilt(iw, 0) then
        ()
    else let
        val fit = image_fit_for(c, d)
        val column_h = bind_image_size(d, i, colw, fit, iw, ih)
    in
        work_image_fit_saw(c, column_h)
    end
end

datatype EmbedScope =
      EmbedWhole
    | EmbedAnchored

fun embed_scope{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int): EmbedScope =
    if ige(doc_find_child(d, i, KWikiBlock), 0) orelse ige(doc_find_child(d, i, KWikiHeading), 0)
    then
        EmbedAnchored
    else
        EmbedWhole

fun embedded_target{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    scope: EmbedScope,
    anchor: !Buf
): AnchorTarget =
    case+ scope of
    | EmbedWhole() => @{found = true, start = 0, finish = doc_text_len(d), marker = 0}
    | EmbedAnchored() => doc_resolve_anchor(d, anchor)

fun embedded_target_height{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    target: AnchorTarget,
    lh: PxSumNat
): int =
    if not(target.found) then
        lh
    else let
        val first = doc_line_of(d, target.start)
        val last = doc_line_of(d, imax(target.start, isub(target.finish, 1)))
    in
        imax(lh, isub(iadd(doc_line_y(d, last), doc_line_step(d, last)), doc_line_y(d, first)))
    end

fun embedded_content_height{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    scope: EmbedScope,
    anchor: !Buf,
    lh: PxSumNat
): int = let
    val target = embedded_target(d, scope, anchor)
in
    embedded_target_height(d, target, lh)
end

fun prepare_embedded_view{nD1,tD1:nat}(
    f: !Font,
    doc: !DocOf(nD1, tD1),
    cache: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    path: !Buf,
    lh: PxSumNat,
    width: int,
    scope: EmbedScope,
    anchor: !Buf
): [h:int | h >= ~1] int(h) = let
    val target = embedded_target(doc, scope, anchor)
    val () = doc_set_view_range(doc, target.start, target.finish)
    val restored: bool =
        if font_text_active(f) then
            cache_view_restore(f, doc, cache, path, width)
        else
            false
    val allowed: bool = if restored then true else work_allow(cache)
in
    if allowed then let
        val previous = work_scope(cache)
        var scope: EmbedWorkScope = previous
        val () = scope.document := doc_identity(doc)
        val () = scope.anchorLine := doc_line_of(doc, target.start)
        val () = scope.scroll := previous.childDelta
        val () = scope.band := EmbedWorkVisible()
        val () = work_set_scope(cache, scope)
        val height = prepare_document_layout(f, doc, cache, r, vault, lh, width, ViewRead)
        val () = work_set_scope(cache, previous)
    in
        height
    end else
        ~1
end

fun measure_loaded_embed{l:nat | l < MAX_EMBED_DEPTH}(
    f: !Font,
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    shown: !Buf,
    anchor: !Buf,
    scope: EmbedScope,
    outer: int(l),
    lh: PxSumNat,
    colw: int,
    stamp: EmbedSourceStamp
): int =
    case+ embed_take(c, shown, stamp, outer + 1) of
    | ~EmbedTaken(child) => let
            val height = prepare_embedded_view(
                f,
                child,
                c,
                r,
                vault,
                shown,
                lh,
                embed_text_width(f, r, colw),
                scope,
                anchor
            )
            val content =
                if ilt(height, 0) then
                    ~1
                else
                    iadd(
                        imax(lh, embedded_content_height(child, scope, anchor, lh)),
                        EMBED_FRAME_PADDING_PIXELS
                    )
            val () = save_embed_cache(c, shown, stamp, child, colw, lh)
        in
            content
        end
    (* a note not answered yet keeps the height it had (not measured: ~1); one that cannot be read is a box *)
    | ~EmbedAsked() => ~1
    | ~EmbedUnread() => iadd(lh, EMBED_FRAME_PADDING_PIXELS)

fun measure_embedded_height{l:nat}(
    f: !Font,
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    shown: !Buf,
    anchor: !Buf,
    scope: EmbedScope,
    outer: int(l),
    lh: PxSumNat,
    colw: int
): int =
    case+ embed_source(c, shown, outer) of
    | ~EmbedTooDeep() => iadd(lh, EMBED_FRAME_PADDING_PIXELS)
    (* an unanswered source keeps the height it had (not measured: ~1) *)
    | ~EmbedPending() => ~1
    | ~EmbedMissing() => iadd(lh, EMBED_FRAME_PADDING_PIXELS)
    | ~EmbedReady(mtime) =>
        if not(work_has_document(c.embeds, shown, mtime)) andalso not(work_allow(c)) then
            ~1
        else
            measure_loaded_embed(f, c, r, vault, shown, anchor, scope, outer, lh, colw, mtime)

fun embedded_height{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    i: int,
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    shown: !Buf,
    lh: PxSumNat,
    colw: int
): int = let
    var anchor = buf_make(EMBEDDED_HEIGHT_ANCHOR_INITIAL_BYTES)
    val () = take_anchor(d, i, anchor)
    val scope = embed_scope(d, i)
    val height =
        measure_embedded_height(f, c, r, vault, shown, anchor, scope, doc_embed_level(d), lh, colw)
    val () = buf_free(anchor)
in
    height
end

fun resolve_embed_height{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    i: int,
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    shown: !Buf,
    lh: PxSumNat,
    width: int
): int = let

in
    embedded_height(f, d, i, c, r, vault, shown, lh, width)
end

fun bind_embed_height{nD1,tD1:nat}{k:nat | k < nD1}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    i: int(k),
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    shown: !Buf,
    lh: PxSumNat,
    colw: int
): void = let
    val width = embed_frame_width(colw, embed_box_indent(f, r, d, i))
    val dh = resolve_embed_height(f, d, i, c, r, vault, shown, lh, width)
    val old_h = doc_node_height_at(d, i)
    val () =
        if ige(dh, 0) andalso ine(old_h, dh) then
            doc_bump_ver(d)
        else
            ()
in
    if ige(dh, 0) then (
        doc_set_at(d, i, NF_HEIGHT, dh);
        doc_set_at(d, i, NF_AUX, dh)
    ) else
        ()
end

#define MEDIA_FOLDER_COUNT 3

(* The folders of memo_media_sub in order (the one tried is MEDIA_FOLDER_COUNT - left), the first
   that holds the file wins
   (shown becomes it); false while one asked of them is unanswered. *)
fun try_media_folders{n:nat | n <= MEDIA_FOLDER_COUNT} .<n>. (
    left: int(n),
    c: &Cache >> _,
    vault: !Buf,
    rel: !Buf,
    shown: &Buf >> Buf
): bool =
    if left = 0 then
        true
    else let
        var found = buf_make(0)
        val hit = memo_media(c, vault, MEDIA_FOLDER_COUNT - left, rel, found)
    in
        case+ hit of
        | MemoUnknown() => let
                val () = buf_free(found)
            in
                false
            end
        | MemoYes() => let
                val () = buffer_clear(shown)
                val () = buffer_append_all(shown, found)
                val () = buf_free(found)
            in
                true
            end
        | MemoNo() => let
                val () = buf_free(found)
            in
                try_media_folders(left - 1, c, vault, rel, shown)
            end
    end

(* The file a media link names, by the answers the shell gave (resolution, whether the
   file is there, the media folders); false while one of them is still a request, and
   then shown is not the file. *)
fun resolve_media_path{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    i: int,
    vault: !Buf,
    c: &Cache >> _,
    rel: &Buf >> Buf,
    full: &Buf >> Buf,
    shown: &Buf >> Buf
): bool = let
    val () = take_path(d, i, rel)
in
    if not(memo_resolve(c, vault, rel, full)) then
        false
    else if ieq(buf_len(full), 0) then let
        val () = rejected_link_path(vault, shown)
    in
        true
    end else let
        val () = with_md(full, shown)
    in
        case+ memo_stat(c, shown) of
        | MemoUnknown() => false
        | MemoYes() => true
        | MemoNo() =>
            if igt(buf_len(rel), 0) then (
                (* a file that is not a note: the resolved path as it is, without ".md" *)
                case+ memo_stat(c, full) of
                | MemoUnknown() => false
                | MemoYes() => let
                        val () = buffer_clear(shown)
                        val length = buf_len(full)
                        val () = buffer_append_range(shown, full, 0, length)
                    in
                        true
                    end
                | MemoNo() => try_media_folders(MEDIA_FOLDER_COUNT, c, vault, rel, shown)
            ) else
                true
    end
end
