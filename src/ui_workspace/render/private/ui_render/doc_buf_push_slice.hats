fun doc_buf_push_range_m{nD1,tD1:nat}{i:nat}{e:int | i <= e; e <= tD1} .<e-i>. (
    d: !DocOf(nD1, tD1),
    i: int(i),
    e: int(e),
    dst: &Buf >> _
): void =
    if i < e then let
        prval () = doc_bounds(d)
        val () = buf_push(dst, doc_byte_at(d, i))
    in
        doc_buf_push_range_m(d, i + 1, e, dst)
    end else
        ()

fun doc_buf_push_range{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    i: int,
    en: int,
    dst: &Buf >> _
): void = let
    val tl = doc_text_len(d)
    val span = span_in(tl, i, en)
in
    if span.start >= 0 then
        doc_buf_push_range_m(d, span.start, span.finish, dst)
    else if igt(en, tl) then let
        (* a span running past the text is copied up to its end *)
        val head = span_in(tl, i, tl)
    in
        if head.start >= 0 then
            doc_buf_push_range_m(d, head.start, head.finish, dst)
        else
            ()
    end else
        ()
end

(* An index outside the nodes names no node: the destination stays empty. *)
fun take_path_at{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    dst: &Buf >> _
): void = let
    val kd = doc_find_child(d, i, KLinkDest)
    val kw = (
        if ilt(kd, 0) then
            doc_find_child(d, i, KWikiTarget)
        else
            ~1
    )
    val target = (if ige(kd, 0) then kd else kw)
in
    case+ node_ix(doc_node_count(d), target) of
    | @{found = true, at = x} =>
        doc_buf_push_range(d, doc_node_start_at(d, x), doc_node_end_at(d, x), dst)
    | @{found = false, at = _} =>
        take_path_run(d, ScanSeek(), doc_node_start_at(d, i), doc_node_end_at(d, i), dst)
end

implement take_path(d, i, dst) = let
    val () = buffer_clear(dst)
in
    case+ node_ix(doc_node_count(d), i) of
    | @{found = true, at = x} => take_path_at(d, x, dst)
    | @{found = false, at = _} => ()
end

fun take_anchor_at{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    dst: &Buf >> _
): void = let
    val kb = doc_find_child(d, i, KWikiBlock)
    val kh = (
        if ilt(kb, 0) then
            doc_find_child(d, i, KWikiHeading)
        else
            ~1
    )
    val target = (if ige(kb, 0) then kb else kh)
in
    case+ node_ix(doc_node_count(d), target) of
    | @{found = true, at = x} => let
            val cs0 = doc_node_start_at(d, x)
            val ce = doc_node_end_at(d, x)
            val cs = (
                if ilt(cs0, ce) then (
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
            ): int
        in
            doc_buf_push_range(d, cs, ce, dst)
        end
    | @{found = false, at = _} => ()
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
fun rejected_link_path(vault: !Buf, shown: &Buf >> Buf): void = let
    val () = buffer_clear(shown)
    val length = buf_len(vault)
    val () = buffer_append_range(shown, vault, 0, length)
in
    buffer_append_string(shown, "/.rejected-link.md")
end

implement with_md(path, dst) = let
    val () = buffer_clear(dst)
    val () = buffer_append_range(dst, path, 0, buf_len(path))
in
    buffer_append_string_if(
        dst,
        toggle_of(igt(buf_len(path), 0) andalso not(ends(path, ".md") orelse is_image_path(path))),
        ".md"
    )
end

(* The image from the bytes the shell read (NeedFile): a file that is not there or not read is
   a failed load (logged by img_load), as a failed read was. *)
fun image_input(file: FileRead): TextFileResult =
    case+ file of
    | ~FileBytes(b) => TextFile(b)
    | ~FileMissing() => TextFileError(~1)
    | ~FileRejected(e) => TextFileError(~1)

fun load_tex(file: FileRead, path: !Buf, r: !Rend, w: &int >> _, h: &int >> _): uint = let
    val im = img_open()
    val p = buffer_c_string(path)
    val ok = img_load(im, p, image_input(file))
    (* a failed load is logged by img_load; an upload that yields no texture is logged here *)
    val uploaded = if ieq(ok, 1) then img_upload(im, r) else 0u
    val tex =
        if ieq(ok, 1) andalso not(texture_is_valid(uploaded)) then let
            val () = println!("event=image_upload status=failed reason=no_texture")
        in
            uploaded
        end else
            uploaded
    val () = w := image_width(im)
    val () = h := image_height(im)
    val () = img_free(im)
in
    tex
end

(* The image is read by the shell (a request until then): a texture that is not loaded yet is
   not cached, and reads as none with a negative size (the size of a failed load is 0). *)
fun ensure_tex_miss(c: &Cache >> _, path: !Buf, r: !Rend, w: &int >> _, h: &int >> _): uint =
    case+ memo_take_file(c, path, IMAGE_MAX_FILE_BYTES) of
    | ~None_vt() => let
            val () = w := ~1
            val () = h := ~1
        in
            0u
        end
    | ~Some_vt(file) => let
            val t = load_tex(file, path, r, w, h)
            val owned = buffer_clone(path)
            val () = c := cache_put(c, owned, t, w, h)
        in
            t
        end

fun ensure_tex(c: &Cache >> _, path: !Buf, r: !Rend, w: &int >> _, h: &int >> _): uint = let
    var tex: uint = 0u
    var iw: int = 0
    var ih: int = 0
    var hit: Toggle = Off
    val c2 = cache_lookup(c, path, tex, iw, ih, hit)
    val () = c := c2
in
    if is_on(hit) then let
        val () = w := iw
        val () = h := ih
    in
        tex
    end else
        ensure_tex_miss(c, path, r, w, h)
end

fun skip_spaces_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e)
): [q:int | p <= q; q <= e] int(q) =
    if p < e then let
        prval () = doc_bounds(d)
        val c = doc_byte_at(d, p)
    in
        if ieq(c, 32) orelse ieq(c, 9) then
            skip_spaces_m(d, p + 1, e)
        else
            p
    end else
        e

fun skip_spaces{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int): int = let
    val span = span_in(doc_text_len(d), p, en)
in
    if span.start >= 0 then
        skip_spaces_m(d, span.start, span.finish)
    else
        en
end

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

fun image_request(w: ImageSide, h: ImageSide, over: ImageOver): ImageRequest =
    @{w = w, h = h, over = over}

fun image_request_none(): ImageRequest = image_request(0, 0, 0)

fun image_over_any(a: ImageOver, b: ImageOver): ImageOver = if a > 0 then a else b

(* The end of the digit run from p, after a value past PX_MAX was met in it. *)
fun skip_digits_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e)
): int =
    if p < e then let
        prval () = doc_bounds(d)
        val c = doc_byte_at(d, p)
    in
        if c >= 48 then
            (if c <= 57 then skip_digits_m(d, p + 1, e) else p)
        else
            p
    end else
        e

(* The digit run from p: its end, its value (at most PX_MAX) and whether it went past PX_MAX
   (then the value is 0). *)
fun parse_digits_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}{a:nat | a <= PX_MAX} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e),
    acc: int(a)
): @(int, ImageSide, ImageOver) =
    if p < e then let
        prval () = doc_bounds(d)
        val c = doc_byte_at(d, p)
    in
        if c >= 48 then (
            if c <= 57 then let
                val next = acc * 10 + (c - 48)
            in
                if next <= PX_MAX_VALUE then
                    parse_digits_m(d, p + 1, e, next)
                else
                    @(skip_digits_m(d, p + 1, e), 0, 1)
            end else
                @(p, acc, 0)
        ) else
            @(p, acc, 0)
    end else
        @(e, acc, 0)

fun parse_digits{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    p: int,
    en: int
): @(int, ImageSide, ImageOver) = let
    val span = span_in(doc_text_len(d), p, en)
in
    if span.start >= 0 then
        parse_digits_m(d, span.start, span.finish, 0)
    else
        @(en, 0, 0)
end

fun parse_image_dim{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    p1: int,
    en: int,
    w: ImageSide,
    wo: ImageOver
): ImageRequest = let
    val p2 = skip_spaces(d, p1, en)
in
    if ilt(p2, en) then (
        case+ text_ix(doc_text_len(d), p2) of
        | @{found = false, at = _} => image_request(0, 0, wo)
        | @{found = true, at = q2} => let
                val c = doc_byte_at(d, q2)
                prval () = doc_bounds(d)
            in
                if ieq(c, 120) orelse ieq(c, 88) then let
                    val p3 = skip_spaces(d, q2 + 1, en)
                    val @(p4, h, ho) = parse_digits(d, p3, en)
                    val p5 = skip_spaces(d, p4, en)
                    val over = image_over_any(wo, ho)
                in
                    if ieq(p5, en) andalso h > 0 then
                        image_request(w, h, over)
                    else
                        image_request(w, 0, over)
                end else
                    image_request(0, 0, wo)
            end
    ) else if ieq(p2, en) then
        image_request(w, 0, wo)
    else
        image_request(0, 0, wo)
end

(* A side past PX_MAX is rejected and read as absent: of "WxH" with W rejected only the height
   is kept, as for "xH". *)
fun parse_image_size_str{nD1,tD1:nat}(d: !DocOf(nD1, tD1), st: int, en: int): ImageRequest = let
    val p0 = skip_spaces(d, st, en)
in
    if ilt(p0, en) then (
        case+ text_ix(doc_text_len(d), p0) of
        | @{found = false, at = _} => image_request_none()
        | @{found = true, at = q0} => let
                val c0 = doc_byte_at(d, q0)
                prval () = doc_bounds(d)
            in
                if ieq(c0, 120) orelse ieq(c0, 88) then let
                    val p1 = skip_spaces(d, q0 + 1, en)
                    val @(p2, h, ho) = parse_digits(d, p1, en)
                    val p3 = skip_spaces(d, p2, en)
                in
                    if ieq(p3, en) andalso h > 0 then
                        image_request(0, h, ho)
                    else
                        image_request(0, 0, ho)
                end else let
                    val @(p1, w, wo) = parse_digits(d, p0, en)
                in
                    if w > 0 then
                        parse_image_dim(d, p1, en, w, wo)
                    else if wo > 0 then
                        parse_image_dim(d, p1, en, 0, wo)
                    else
                        image_request_none()
                end
            end
    ) else
        image_request_none()
end

(* The last pipe of [s, e) of the text, searched from its end: its position, or ~1. *)
fun find_last_pipe_m{nD1,tD1:nat}{s:nat}{q:int | s <= q; q <= tD1} .<q-s>. (
    d: !DocOf(nD1, tD1),
    st: int(s),
    q: int(q)
): [r:int | r == ~1 || (s <= r && r < q)] int(r) =
    if q > st then let
        val p = q - 1
    in
        if doc_byte_at(d, p) = CHAR_PIPE then
            p
        else
            find_last_pipe_m(d, st, p)
    end else
        ~1

(* The span is the renderer's one parse (span_in): a span that is not one has no pipe. *)
fun find_last_pipe{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    st: int,
    en: int
): [r:int | ~1 <= r; r < SZ_MAX] int(r) = let
    prval () = doc_bounds(d)
    val span = span_in(doc_text_len(d), st, en)
in
    if span.start >= 0 then
        find_last_pipe_m(d, span.start, span.finish)
    else
        ~1
end
