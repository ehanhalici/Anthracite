fn image_slice_size{nD1,tD1:nat}{s:nat}{e:int | s <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e)
):<1> ImageRequest = let
    prval () = doc_bounds(d)
    val [r:int] pipe = find_last_pipe(d, st, en)
    val parse_st = (if pipe >= 0 then pipe + 1 else st): [q:int | s <= q; q <= e] int(q)
in
    parse_image_size_str(d, parse_st, en)
end

(* The size the text of node i names; a node span that is not one of the text (span_in) names
   none. *)
fn image_node_text_size{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(k)
):<1> ImageRequest = let
    val @{start = a, finish = b} =
        span_in(doc_text_len(d), doc_node_start_at(d, i), doc_node_end_at(d, i))
in
    if a >= 0 then
        image_slice_size(d, a, b)
    else
        image_request_none()
end

(* The end of [st, en) of the text before a closing "]" or ")". *)
fn trim_one_bracket{nD1,tD1:nat}{s:nat}{e:int | s <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e)
):<!ntm> [t:int | s <= t; t <= e] int(t) =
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
fn trim_brackets{nD1,tD1:nat}{s:nat}{e:int | s <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e)
):<!ntm> [t:int | s <= t; t <= e] int(t) =
    if en - st < 2 then
        trim_one_bracket(d, st, en)
    else if doc_byte_at(d, en - 1) = CHAR_RBRACKET andalso doc_byte_at(d, en - 2) = CHAR_RBRACKET
    then
        en - 2
    else
        trim_one_bracket(d, st, en)

(* A node span that is not one of the text (span_in) has no size. *)
fn image_node_size_fallback{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(k)
):<1> ImageRequest = let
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

fn image_requested_size{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(k)
):<1> ImageRequest = let
    val ka = doc_find_child(d, i, KWikiAlias)
in
    if ka >= 0 then
        image_node_text_size(d, ka)
    else let
        val kt = doc_find_child(d, i, KText)
    in
        if kt >= 0 then
            image_node_text_size(d, kt)
        else
            image_node_size_fallback(d, i)
    end
end

(* A side of an image scaled as the other side is, by part / whole.
   clamp: a side past PX_MAX is cut there (docs/saf_cekirdek.md, section 9) *)
fn image_scaled{a,b:nat | a <= PX_MAX; b <= PX_MAX}{c:pos}(
    side: int(a),
    part: int(b),
    whole: int(c)
):<> PxNat = let
    prval pf = mul_make{a,b}()
    prval () = arith_mul_nat_bound{PX_MAX,PX_MAX}(pf)
    prval () = quotient_le{a * b,c}()
    val scaled = llint_ndiv(llint_mul(llint_of_int(side), llint_of_int(part)), llint_of_int(whole))
in
    if scaled <= 16777216LL then
        int_of_llint(scaled)
    else
        PX_MAX_VALUE
end

(* An image's width in a column max_w wide: the width asked for, else its own. *)
fn calc_image_dw(iw: ImagePx, req_w: ImageSide, max_w: PxNat):<> PxNat = let
    val base_w = (
        if req_w > 0 then
            req_w
        else if iw <= 0 then
            32
        else
            iw
    ): PxNat
in
    min(max_w, max(base_w, 16))
end

(* Its height dw wide: the height asked for, else the one that keeps its aspect. *)
fn calc_image_dh(ih: ImagePx, iw: ImagePx, req_h: ImageSide, dw: PxNat):<> PxNat =
    if req_h > 0 then
        req_h
    else if iw <= 0 then
        32
    else
        max(9, image_scaled(max(0, ih), dw, iw))

(* An image's width, w, and height, h, as a box shows it. *)
typedef ImageBoxSize = @{
    w = PxNat,
    h = PxNat
}

(* An image dw wide and dh high as fit sizes it: as it is, unless the fit is the box's and the
   image is higher than the box may be; then most high and narrower by the same factor,
   most / dh. *)
fn image_box_size{h:nat | h <= PX_MAX}(dw: PxNat, dh: int(h), fit: ImageFit):<> ImageBoxSize =
    case+ fit.to of
    | ImageFitToColumn() => @{w = dw, h = dh}
    | ImageFitToBox() => let
            val most = fit.most
        in
            if dh > most then
                @{w = max(9, image_scaled(dw, most, dh)), h = most}
            else
                @{w = dw, h = dh}
        end

(* An image's size in a column colw wide: box as it is drawn, column_h its height before the box's
   fit. The layout, the drawing and the point's hit test all take it from here. *)
fn image_fitted_size(
    iw: ImagePx,
    ih: ImagePx,
    req_w: ImageSide,
    req_h: ImageSide,
    colw: PxNat,
    fit: ImageFit
):<> @{column_h = PxNat, box = ImageBoxSize} = let
    val dw = calc_image_dw(iw, req_w, colw)
    val column_h = calc_image_dh(ih, iw, req_h, dw)
in
    @{column_h = column_h, box = image_box_size(dw, column_h, fit)}
end

(* The height of an image, an embed or a formula: the layout's, and the copy in the node's aux that the
   geometry snapshot keeps. *)
fn media_height_put{nD1,tD1:nat}{k:nat | k < nD1}{h:nat | h <= I32_MAX}(
    d: !DocOf(nD1, tD1),
    i: int(k),
    h: int(h)
):<1> void = let
    val () = doc_layout_store_node_extent(d, i, llint_of_int(h))
in
    doc_node_set_aux_at(d, i, h)
end

fn bind_image_size{nD1,tD1:nat}{k:nat | k < nD1}(
    c: &Cache >> _,
    d: !DocOf(nD1, tD1),
    i: int(k),
    colw: PxNat,
    fit: ImageFit,
    iw: ImagePx,
    ih: ImagePx
):<1> PxNat = let
    val req = image_requested_size(d, i)
    val size = image_fitted_size(iw, ih, req.w, req.h, colw, fit)
    val column_h = size.column_h
    val dh = size.box.h
    val changed = doc_node_extent_at(d, i) != llint_of_int(dh)
    val () = if changed then doc_bump_ver(d) else ()
    val () =
        if changed andalso req.over > 0 then
            (* an image whose requested size is past its bound: reported once each time the
               bound height of the node changes *)
            cache_report(c, ReportImageSizeOver(i, dh))
        else
            ()
    val () = media_height_put(d, i, dh)
in
    column_h
end

fn bind_image_height{nD1,tD1:nat}{k:nat | k < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(k),
    c: &Cache >> _,
    r: !Rend,
    shown: !Buf,
    colw: PxNat
):<1> void = let
    var iw: ImagePx = 0
    var ih: ImagePx = 0
    val () = (* only the size is read here: a failed load is logged by load_tex and the draw site shows the placeholder *)
        seen_uint(ensure_tex(c, shown, r, iw, ih))
in
    (* an image not read yet (a negative size) keeps the height it had *)
    if iw < 0 then
        ()
    else let
        val fit = image_fit_for(c, d)
        val column_h = bind_image_size(c, d, i, colw, fit, iw, ih)
    in
        work_image_fit_saw(c, column_h)
    end
end

datatype EmbedScope =
      EmbedWhole
    | EmbedAnchored

fn embed_scope{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix)):<1> EmbedScope =
    if doc_find_child(d, i, KWikiBlock) >= 0 orelse doc_find_child(d, i, KWikiHeading) >= 0 then
        EmbedAnchored
    else
        EmbedWhole

(* The part of a text of t bytes that an embed shows; [0, 0) when it names none. *)
typedef EmbedTarget(t:int) = [b:bool][s,f:nat |
    s <= t;
    f <= t;
    s <= DOC_TEXT_MAX;
    f <= DOC_TEXT_MAX;
    b || (s == 0 && f == 0)
] @{
    found = bool(b),
    start = int(s),
    finish = int(f)
}

fn embedded_target{n,t:nat}(
    d: !DocOf(n, t),
    scope: EmbedScope,
    anchor: !Buf
):<1> EmbedTarget(t) = let
    prval () = doc_bounds(d)
in
    case+ scope of
    | EmbedWhole() => @{found = true, start = 0, finish = doc_text_len(d)}
    | EmbedAnchored() => let
            val target = doc_resolve_anchor(d, anchor)
            val start = target.start
            val finish = target.finish
            val length = doc_text_len(d)
        in
            (* a target that does not lie in the text is none *)
            if max(start, finish) <= length then
                @{found = target.found, start = start, finish = finish}
            else
                @{found = false, start = 0, finish = 0}
        end
end

(* The line of the last byte of [start, finish), or of start when that is empty. *)
fn target_last_line{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    start: DocPos,
    finish: DocPos
):<1> [l:nat | l < DOC_LINE_MAX] int(l) =
    if finish > start then
        doc_line_of(d, finish - 1)
    else
        doc_line_of(d, start)

fn target_height{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    start: DocPos,
    finish: DocPos,
    lh: PxSumNat
):<1> WindowH = let
    val first = doc_line_of(d, start)
    val last = target_last_line(d, start, finish)
in
    max(lh, docpx_offset(doc_line_top(d, last) + doc_line_extent(d, last), doc_line_top(d, first)))
end

fn embedded_target_height{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    target: EmbedTarget(tD1),
    lh: PxSumNat
):<1> WindowH =
    if target.found then
        target_height(d, target.start, target.finish, lh)
    else
        lh

fn embedded_content_height{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    scope: EmbedScope,
    anchor: !Buf,
    lh: PxSumNat
):<1> WindowH = let
    val target = embedded_target(d, scope, anchor)
in
    embedded_target_height(d, target, lh)
end

(* The height of an embed's box, ~1 when it is not measured yet. *)
typedef EmbedHeight = [h:int | ~1 <= h; h <= WINDOW_Y_MAX + PX_MAX] int(h)

(* The laid-out height of an embedded document, ~1 when it may not be laid out yet. *)
typedef EmbedViewHeight = [h:int | ~1 <= h; h <= DOC_PX_MAX] llint(h)

fn prepare_embedded_view{nD1,tD1:nat}(
    f: !Font,
    doc: !DocOf(nD1, tD1),
    cache: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    path: !Buf,
    lh: PxSumNat,
    width: PxNat,
    scope: EmbedScope,
    anchor: !Buf
):<1> EmbedViewHeight = let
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
        val () = scope.scroll := llint_of_int(previous.childDelta)
        val () = scope.band := EmbedWorkVisible()
        val () = work_set_scope(cache, scope)
        val height = prepare_document_layout(f, doc, cache, r, vault, lh, width, ViewRead)
        val () = work_set_scope(cache, previous)
    in
        height
    end else
        llint_of_int(~1)
end

fn measure_loaded_embed{l:nat | l < MAX_EMBED_DEPTH}(
    f: !Font,
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    shown: !Buf,
    anchor: !Buf,
    scope: EmbedScope,
    outer: int(l),
    lh: PxSumNat,
    colw: PxNat,
    stamp: EmbedSourceStamp
):<1> EmbedHeight =
    case+ embed_take(f, c, shown, stamp, outer + 1) of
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
            val content = (
                if height < 0LL then
                    ~1
                else
                    max(lh, embedded_content_height(child, scope, anchor, lh))
                        + EMBED_FRAME_PADDING_PIXELS
            ): EmbedHeight
            val () = save_embed_cache(c, shown, stamp, child, colw, lh)
        in
            content
        end
    (* a note not answered yet keeps the height it had (not measured: ~1); one that cannot be read is a box *)
    | ~EmbedAsked() => ~1
    | ~EmbedUnread() => lh + EMBED_FRAME_PADDING_PIXELS

fn measure_embedded_height{l:nat}(
    f: !Font,
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    shown: !Buf,
    anchor: !Buf,
    scope: EmbedScope,
    outer: int(l),
    lh: PxSumNat,
    colw: PxNat
):<1> EmbedHeight =
    case+ embed_source(c, shown, outer) of
    | ~EmbedTooDeep() => lh + EMBED_FRAME_PADDING_PIXELS
    (* an unanswered source keeps the height it had (not measured: ~1) *)
    | ~EmbedPending() => ~1
    | ~EmbedMissing() => lh + EMBED_FRAME_PADDING_PIXELS
    | ~EmbedReady(mtime) =>
        if not(work_has_document(c.embeds, shown, mtime)) andalso not(work_allow(c)) then
            ~1
        else
            measure_loaded_embed(f, c, r, vault, shown, anchor, scope, outer, lh, colw, mtime)

fn embedded_height{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    shown: !Buf,
    lh: PxSumNat,
    colw: PxNat
):<1> EmbedHeight = let
    var anchor = buf_make(EMBEDDED_HEIGHT_ANCHOR_INITIAL_BYTES)
    val () = take_anchor(d, i, anchor)
    val scope = embed_scope(d, i)
    val height =
        measure_embedded_height(f, c, r, vault, shown, anchor, scope, doc_embed_level(d), lh, colw)
    val () = buf_free(anchor)
in
    height
end

fn bind_embed_height{nD1,tD1:nat}{k:nat | k < nD1}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    i: int(k),
    c: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    shown: !Buf,
    lh: PxSumNat,
    colw: PxNat
):<1> void = let
    val width = embed_frame_width(colw, embed_box_indent(f, r, d, i))
    val dh = embedded_height(f, d, i, c, r, vault, shown, lh, width)
in
    if dh >= 0 then let
        val () =
            if doc_node_extent_at(d, i) != llint_of_int(dh) then
                doc_bump_ver(d)
            else
                ()
    in
        media_height_put(d, i, dh)
    end else
        ()
end

#define MEDIA_FOLDER_COUNT 3

(* The folder tried when n folders are left. *)
fn media_folder{n:pos | n <= MEDIA_FOLDER_COUNT}(left: int(n)):<> MediaFolder =
    if left = 3 then
        MemoInAttachments()
    else if left = 2 then
        MemoInAssets()
    else
        MemoInImages()

(* The media folders in order (media_folder), the first that holds the file wins (shown becomes
   it); false while one asked of them is unanswered. *)
fun try_media_folders{n:nat | n <= MEDIA_FOLDER_COUNT} .<n>. (
    left: int(n),
    c: &Cache >> _,
    vault: !Buf,
    rel: !Buf,
    shown: &Buf >> Buf
):<1> bool =
    if left = 0 then
        true
    else let
        var found = buf_make(0)
        val hit = memo_media(c, vault, media_folder(left), rel, found)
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
fn resolve_media_path{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    vault: !Buf,
    c: &Cache >> _,
    rel: &Buf >> Buf,
    full: &Buf >> Buf,
    shown: &Buf >> Buf
):<1> bool = let
    val () = take_path(d, i, rel)
in
    case+ memo_resolve(c, vault, rel, full) of
    | MemoLinkAsked() => false
    | MemoLinkUntold() => let
            val () = untold_link_path(vault, rel, shown)
        in
            try_media_folders(MEDIA_FOLDER_COUNT, c, vault, rel, shown)
        end
    | MemoLinkTold() =>
        if buf_len(full) = 0 then let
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
                if buf_len(rel) > 0 then (
                    (* a file that is not a note: the resolved path as it is, without ".md" *)
                    case+ memo_stat(c, full) of
                    | MemoUnknown() => false
                    | MemoYes() => let
                            val () = buffer_clear(shown)
                            val length = buf_len(full)
                            val () = buffer_append_range_of(shown, full, 0, length)
                        in
                            true
                        end
                    | MemoNo() => try_media_folders(MEDIA_FOLDER_COUNT, c, vault, rel, shown)
                ) else
                    true
        end
end
