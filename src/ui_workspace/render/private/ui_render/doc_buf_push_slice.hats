fun doc_buf_push_range_m{nD1,tD1:nat}{i:nat}{e:int | i <= e; e <= tD1} .<e-i>. (
    d: !DocOf(nD1, tD1),
    i: int(i),
    e: int(e),
    dst: &Buf >> _
):<1> void =
    if i < e then let
        prval () = doc_bounds(d)
        val () = buf_push(dst, doc_byte_at(d, i))
    in
        doc_buf_push_range_m(d, i + 1, e, dst)
    end else
        ()

fn doc_buf_push_range{nD1,tD1:nat}{i,e:int}(
    d: !DocOf(nD1, tD1),
    i: int(i),
    en: int(e),
    dst: &Buf >> _
):<1> void = let
    val tl = doc_text_len(d)
    val span = span_in(tl, i, en)
in
    if span.start >= 0 then
        doc_buf_push_range_m(d, span.start, span.finish, dst)
    else if en <= tl then
        ()
    else let
        (* a span running past the text is copied up to its end *)
        val head = span_in(tl, i, tl)
    in
        if head.start >= 0 then
            doc_buf_push_range_m(d, head.start, head.finish, dst)
        else
            ()
    end
end

(* An index outside the nodes names no node: the destination stays empty. *)
fn take_path_at{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    dst: &Buf >> _
):<1> void = let
    val kd = doc_find_child(d, i, KLinkDest)
    val target = (
        if kd < 0 then
            doc_find_child(d, i, KWikiTarget)
        else
            kd
    ): NodeRefOf(nD1)
in
    if target >= 0 then
        doc_buf_push_range(d, doc_node_start_at(d, target), doc_node_end_at(d, target), dst)
    else
        take_path_run(d, ScanSeek(), doc_node_start_at(d, i), doc_node_end_at(d, i), dst)
end

implement take_path(d, i, dst) = let
    val () = buffer_clear(dst)
in
    case+ node_ix(doc_node_count(d), i) of
    | @{found = true, at = x} => take_path_at(d, x, dst)
    | @{found = false, at = _} => ()
end

fn take_anchor_at{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    dst: &Buf >> _
):<1> void = let
    val kb = doc_find_child(d, i, KWikiBlock)
    val target = (
        if kb < 0 then
            doc_find_child(d, i, KWikiHeading)
        else
            kb
    ): NodeRefOf(nD1)
in
    if target >= 0 then let
        val cs0 = doc_node_start_at(d, target)
        val ce = doc_node_end_at(d, target)
        val cs = (
            if cs0 < ce then (
                case+ text_ix(doc_text_len(d), cs0) of
                | @{found = true, at = q} =>
                    if doc_byte_at(d, q) = CHAR_HASH then let
                        prval () = doc_bounds(d)
                    in
                        q + 1
                    end else
                        cs0
                | @{found = false, at = _} => cs0
            ) else
                cs0
        ): DocPos
    in
        doc_buf_push_range(d, cs, ce, dst)
    end else
        ()
end

implement take_anchor(d, i, dst) = let
    val () = buffer_clear(dst)
in
    case+ node_ix(doc_node_count(d), i) of
    | @{found = true, at = x} => take_anchor_at(d, x, dst)
    | @{found = false, at = _} => ()
end

(* What stands for a link that may not be used (vault_resolve gave no path): a file that
   is never there, so the link shows as one to a missing file. *)
fn rejected_link_path(vault: !Buf, shown: &Buf >> Buf):<1> void = let
    val () = buffer_clear(shown)
    val length = buf_len(vault)
    val () = buffer_append_range_of(shown, vault, 0, length)
in
    buffer_append_string(shown, "/.rejected-link.md")
end

(* What stands for a link a cut search did not find: a file that is never there, named as the link
   is, so the link is drawn as one to a missing file of that name. *)
fn untold_link_path(vault: !Buf, rel: !Buf, shown: &Buf >> Buf):<1> void = let
    var name = buf_make(64)
    val () = base_name(rel, name)
    var path = buffer_clone(vault)
    val () = buffer_append_string(path, "/.untold-link/")
    val () = buffer_append_all(path, name)
    val () = with_md(path, shown)
    val () = buf_free(name)
in
    buf_free(path)
end

implement with_md(path, dst) = let
    val () = buffer_clear(dst)
    val () = buffer_append_all(dst, path)
in
    buffer_append_string_if(
        dst,
        toggle_of(buf_len(path) > 0 andalso not(ends(path, ".md") orelse is_image_path(path))),
        ".md"
    )
end

(* The image from the bytes the shell read (NeedFile): a file that is not there or not read is
   a failed load (OutcomeUnread), as a failed read was. *)
fn image_input(file: FileRead):<> TextFileResult =
    case+ file of
    | ~FileBytes(b) => TextFile(b)
    | ~FileMissing() => TextFileError(IngressMissing())
    | ~FileRejected(e) => TextFileError(e)

fn load_tex(
    c: &Cache >> _,
    file: FileRead,
    path: !Buf,
    r: !Rend,
    stamp: EmbedSourceStamp
):<1> HeldTexture = let
    val im = img_open()
    val outcome = img_load(im, image_input(file))
    (* the load is reported (the shell logs it), then an upload that yields no texture *)
    val () = cache_report(c, ReportImageLoad(outcome, buffer_clone(path)))
    val ok = img_present(im)
    val uploaded = if ok = 1 then img_upload(im, r) else 0u
    val () =
        if ok = 1 andalso not(texture_is_valid(uploaded)) then
            cache_report(c, ReportImageNoTexture())
        else
            ()
    val held: HeldTexture = @{
        stamp = stamp,
        tex = uploaded,
        w = image_width(im),
        h = image_height(im),
        seen = cache_frame_now(c)
    }
    val () = img_free(im)
in
    held
end

(* The image is read by the shell (a request until then): one that is not loaded yet is not held,
   and reads as no texture with a negative size (the size of a failed load is 0). The file is asked
   for before its stamp: the shell answers the newest request first, so a file that changes in
   between is held under its older stamp and is loaded again. *)
fn load_image(c: &Cache >> _, path: !Buf, r: !Rend):<1> HeldTexture = let
    val () = memo_ask_file(c, path)
    val @(known, stamp) = memo_stamp_state(c, path)
in
    if not(known) then
        texture_not_loaded()
    else
        case+ memo_take_file(c, path) of
        | ~None_vt() => texture_not_loaded()
        | ~Some_vt(file) => let
                val held = load_tex(c, file, path, r, stamp)
                val () = cache_put_texture(c, buffer_clone(path), held)
            in
                held
            end
end

(* The image at path as it is now: one loaded from an older state of its file is freed and loaded
   again. While the stamp is a request the held image stands. Nothing of this frame draws a freed
   one: the answers do not change during a pass, and the pass after them starts with no quads. *)
fn current_image(c: &Cache >> _, path: !Buf, r: !Rend):<1> HeldTexture = let
    val now = cache_frame_now(c)
    val held = textures_find(c.texts, path, now)
in
    if held.w < 0 then
        load_image(c, path, r)
    else let
        val @(known, stamp) = memo_stamp_state(c, path)
    in
        if not(known) orelse embedded_source_equal(held.stamp, stamp) then
            held
        else let
            val () = textures_drop(c.texts, path)
        in
            load_image(c, path, r)
        end
    end
end

fn ensure_tex(
    c: &Cache >> _,
    path: !Buf,
    r: !Rend,
    w: &ImagePx >> _,
    h: &ImagePx >> _
):<1> uint = let
    val image = current_image(c, path, r)
    val () = w := image.w
    val () = h := image.h
in
    image.tex
end

fun skip_spaces_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e)
):<1> [q:int | p <= q; q <= e] int(q) =
    if p < e then let
        prval () = doc_bounds(d)
        val c = doc_byte_at(d, p)
    in
        if is_space_tab(c) then
            skip_spaces_m(d, p + 1, e)
        else
            p
    end else
        e

(* A requested image side read from the text, at most PX_MAX: a longer digit run is not a size. It
   is rejected (over = 1) and reads as absent (0), so the natural size is used for that side. *)
typedef ImageSide = [v:nat | v <= PX_MAX] int(v)
typedef ImageOver = [o:nat | o <= 1] int(o)

(* A requested image size: its sides (0 when absent) and whether a side was rejected. *)
typedef ImageRequest = @{
    w = ImageSide,
    h = ImageSide,
    over = ImageOver
}

fn image_request(w: ImageSide, h: ImageSide, over: ImageOver):<> ImageRequest =
    @{w = w, h = h, over = over}

fn image_request_none():<> ImageRequest = image_request(0, 0, 0)

fn image_over_any(a: ImageOver, b: ImageOver):<> ImageOver = if a > 0 then a else b

(* The end of the digit run from p, after a value past PX_MAX was met in it. *)
fun skip_digits_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e)
):<!ntm> [q:int | p <= q; q <= e] int(q) =
    if p < e then let
        prval () = doc_bounds(d)
        val c = doc_byte_at(d, p)
    in
        if c < 48 then
            p
        else if c <= 57 then
            skip_digits_m(d, p + 1, e)
        else
            p
    end else
        e

(* The digit run from p: its end, its value (at most PX_MAX) and whether it went past PX_MAX
   (then the value is 0). *)
fun parse_digits{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}{a:nat | a <= PX_MAX} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e),
    acc: int(a)
):<!ntm> [q:int | p <= q; q <= e] @(int(q), ImageSide, ImageOver) =
    if p < e then let
        prval () = doc_bounds(d)
        val c = doc_byte_at(d, p)
    in
        if c < 48 then
            @(p, acc, 0)
        else if c <= 57 then let
            val next = acc * 10 + (c - 48)
        in
            if next <= PX_MAX_VALUE then
                parse_digits(d, p + 1, e, next)
            else let
                val after = skip_digits_m(d, p + 1, e)
            in
                @(after, 0, 1)
            end
        end else
            @(p, acc, 0)
    end else
        @(e, acc, 0)

fn parse_image_dim{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    p1: int(p),
    en: int(e),
    w: ImageSide,
    wo: ImageOver
):<1> ImageRequest = let
    prval () = doc_bounds(d)
    val q = skip_spaces_m(d, p1, en)
in
    if q >= en then
        image_request(w, 0, wo)
    else let
        val c = doc_byte_at(d, q)
    in
        if c = 120 orelse c = 88 then let
            val p3 = skip_spaces_m(d, q + 1, en)
            val @(p4, h, ho) = parse_digits(d, p3, en, 0)
            val p5 = skip_spaces_m(d, p4, en)
            val over = image_over_any(wo, ho)
        in
            if p5 = en andalso h > 0 then
                image_request(w, h, over)
            else
                image_request(w, 0, over)
        end else
            image_request(0, 0, wo)
    end
end

(* A side past PX_MAX is rejected and read as absent: of "WxH" with W rejected only the height
   is kept, as for "xH". *)
fn parse_image_size_str{nD1,tD1:nat}{s:nat}{e:int | s <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e)
):<1> ImageRequest = let
    prval () = doc_bounds(d)
    val q = skip_spaces_m(d, st, en)
in
    if q >= en then
        image_request_none()
    else let
        val c0 = doc_byte_at(d, q)
    in
        if c0 = 120 orelse c0 = 88 then let
            val p1 = skip_spaces_m(d, q + 1, en)
            val @(p2, h, ho) = parse_digits(d, p1, en, 0)
            val p3 = skip_spaces_m(d, p2, en)
        in
            if p3 = en andalso h > 0 then
                image_request(0, h, ho)
            else
                image_request(0, 0, ho)
        end else let
            val @(p1, w, wo) = parse_digits(d, q, en, 0)
        in
            if w > 0 then
                parse_image_dim(d, p1, en, w, wo)
            else if wo > 0 then
                parse_image_dim(d, p1, en, 0, wo)
            else
                image_request_none()
        end
    end
end

(* The last pipe of [s, e) of the text, searched from its end: its position, or ~1. *)
fun find_last_pipe{nD1,tD1:nat}{s:nat}{q:int | s <= q; q <= tD1} .<q-s>. (
    d: !DocOf(nD1, tD1),
    st: int(s),
    q: int(q)
):<!ntm> [r:int | r == ~1 || (s <= r && r < q)] int(r) =
    if q > st then let
        val p = q - 1
    in
        if doc_byte_at(d, p) = CHAR_PIPE then
            p
        else
            find_last_pipe(d, st, p)
    end else
        ~1
