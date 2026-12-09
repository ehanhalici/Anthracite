staload "ui_workspace/text/ui_text_engine.sats"

staload "ui_workspace/visual/ui_wrap_marker.sats"
staload "data_font/text/font_text_draw.sats"

fun iand(a: int, n: int): int = anth_iand(a, n)

fun draw_wrap_arrow(f: !Font, r: !Rend, x: int, y: int, color: uint): void =
    ui_wrap_marker(r, x, y, color)

fun row_base_pos{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rst: int,
    ren: int,
    colx: int,
    scratch: &Buf >> _
): int = let
    val scap = buf_cap(scratch)
    val rlen =
        if igt(ren, rst) then
            doc_slice_buf(d, rst, ren, scratch, scap)
        else
            0
    val is_rtl =
        if igt(rlen, 0) then
            ui_text_line_direction_code(f, scratch, rlen)
        else
            0
    val wc = doc_get_wrap(d)
    val max_w =
        if wc > 0 then
            imul(wc, UI_WRAP_CELL_WIDTH)
        else
            720
    val tw =
        if igt(rlen, 0) then
            font_width_buf(f, r, scratch, rlen)
        else
            0
in
    (* clamp: a row wider than the column (an unbreakable run) leaves no right-align slack and starts at the column *)
    if igt(is_rtl, 0) then iadd(colx, imax(0, isub(max_w, tw))) else colx
end

fun cache_view_release(state: EmbedViewState): void =
    case+ state of
    | ~EmbedViewPending() => ()
    | ~EmbedViewReady(key, geometry) => doc_geometry_dispose(geometry)

fun free_cached_texture(path: Buf, texture: uint): void = let
    val () = buf_free(path)
in
    rend_tex_free(texture)
end

fun free_cached_document(path: Buf, doc: Doc): void = let
    val () = buf_free(path)
in
    doc_free(doc)
end

fun cache_free_walk{n:nat} .<n>. (c: CacheList(n)): void =
    case+ c of
    | ~CNil() => ()
    | ~CWork(state, pins, rest) => let
            val () = work_pins_free(pins)
        in
            cache_free_walk(rest)
        end
    | ~CView(path, stamp, state, rest) => let
            val () = buf_free(path)
            val () = cache_view_release(state)
        in
            cache_free_walk(rest)
        end
    | ~CSelection(_, path, rest) => let
            val () = buf_free(path)
        in
            cache_free_walk(rest)
        end
    | ~CMemo(memo, rest) => let
            val () = memo_free(memo)
        in
            cache_free_walk(rest)
        end
    | ~CCons(p, t, _, _, rest) => let
            val () = free_cached_texture(p, t)
        in
            cache_free_walk(rest)
        end
    | ~CEmbed(p, _, doc, _, _, rest) => let
            val () = free_cached_document(p, doc)
        in
            cache_free_walk(rest)
        end

implement cache_free(c) = cache_free_walk(c)

(* Texture entry of path: a read-only walk (the cache is not rebuilt). *)
fun cache_lookup_at{n:nat} .<n>. (
    c: !CacheList(n),
    path: !Buf,
    tex: &uint >> _,
    w: &int >> _,
    h: &int >> _,
    hit: &Toggle >> _
): void =
    case+ c of
    | CNil() => hit := Off
    | CSelection(_, _, rest) => cache_lookup_at(rest, path, tex, w, h, hit)
    | CMemo(m, rest) => cache_lookup_at(rest, path, tex, w, h, hit)
    | CWork(_, _, rest) => cache_lookup_at(rest, path, tex, w, h, hit)
    | CView(_, _, _, rest) => cache_lookup_at(rest, path, tex, w, h, hit)
    | CEmbed(_, _, _, _, _, rest) => cache_lookup_at(rest, path, tex, w, h, hit)
    | CCons(p, t, iw, ih, rest) =>
        if buffer_equal_from(p, path, 0) then
            (tex := t; w := iw; h := ih; hit := On)
        else
            cache_lookup_at(rest, path, tex, w, h, hit)

fun cache_lookup(
    c: Cache,
    path: !Buf,
    tex: &uint >> _,
    w: &int >> _,
    h: &int >> _,
    hit: &Toggle >> _
): Cache = let
    val () = cache_lookup_at(c, path, tex, w, h, hit)
in
    c
end

fun cache_put(c: Cache, path: Buf, tex: uint, w: int, h: int): Cache = CCons(path, tex, w, h, c)

#define MAX_EMBED_CACHE_ENTRIES 48

(* Unlinks embed entries of path in place: a current one is returned, stale ones are freed. *)
fun cache_take_embed_at{n:nat} .<n>. (
    c: &CacheList(n) >> [m:nat] CacheList(m),
    path: !Buf,
    cur_mt: EmbedSourceStamp
): Option_vt(Doc) =
    case+ c of
    | CNil() => None_vt()
    | @CWork(_, _, rest) => let
            val r = cache_take_embed_at(rest, path, cur_mt)
            prval () = fold@(c)
        in
            r
        end
    | @CView(_, _, _, rest) => let
            val r = cache_take_embed_at(rest, path, cur_mt)
            prval () = fold@(c)
        in
            r
        end
    | @CSelection(_, _, rest) => let
            val r = cache_take_embed_at(rest, path, cur_mt)
            prval () = fold@(c)
        in
            r
        end
    | @CMemo(_, rest) => let
            val r = cache_take_embed_at(rest, path, cur_mt)
            prval () = fold@(c)
        in
            r
        end
    | @CCons(_, _, _, _, rest) => let
            val r = cache_take_embed_at(rest, path, cur_mt)
            prval () = fold@(c)
        in
            r
        end
    | @CEmbed{k}(p, mt, doc, _, _, rest) =>
        if buffer_equal_from(p, path, 0) then let
            val current = embedded_source_equal(mt, cur_mt)
            val tail = rest
            val found = doc
            val () = buf_free(p)
            val () = free@{k}{0}(c)
            val () = c := tail
        in
            if current then
                Some_vt(found)
            else let
                val () = doc_free(found)
            in
                cache_take_embed_at(c, path, cur_mt)
            end
        end else let
            val r = cache_take_embed_at(rest, path, cur_mt)
            prval () = fold@(c)
        in
            r
        end

fun cache_take_embed(c: &Cache >> _, path: !Buf, cur_mt: EmbedSourceStamp): Option_vt(Doc) =
    cache_take_embed_at(c, path, cur_mt)

fun count_embeds{n:nat} .<n>. (c: !CacheList(n), acc: int): int =
    case+ c of
    | CNil() => acc
    | CWork(state, pins, rest) => count_embeds(rest, acc)
    | CView(_, _, _, rest) => count_embeds(rest, acc)
    | CSelection(_, _, rest) => count_embeds(rest, acc)
    | CMemo(m, rest) => count_embeds(rest, acc)
    | CCons(_, _, _, _, rest) => count_embeds(rest, acc)
    | CEmbed(_, _, _, _, _, rest) => count_embeds(rest, iadd(acc, 1))

fun retain_embed_position(path: !Buf, pinned: !Buf, keep: int, position: &int >> _): bool =
    if igt(buf_len(pinned), 0) andalso buffer_equal_from(path, pinned, 0) then
        true
    else let
        val retain = ilt(position, keep)
        val () = position := iadd(position, 1)
    in
        retain
    end

(* Keeps the pinned embed and the first keep others; frees the remaining embeds in place. *)
fun trim_embeds_at{n:nat} .<n>. (
    c: &CacheList(n) >> [m:nat] CacheList(m),
    keep: int,
    pinned: !Buf,
    cur: &int >> _
): void =
    case+ c of
    | CNil() => ()
    | @CWork(_, _, rest) => let
            val () = trim_embeds_at(rest, keep, pinned, cur)
            prval () = fold@(c)
        in
            ()
        end
    | @CView(_, _, _, rest) => let
            val () = trim_embeds_at(rest, keep, pinned, cur)
            prval () = fold@(c)
        in
            ()
        end
    | @CSelection(_, _, rest) => let
            val () = trim_embeds_at(rest, keep, pinned, cur)
            prval () = fold@(c)
        in
            ()
        end
    | @CMemo(_, rest) => let
            val () = trim_embeds_at(rest, keep, pinned, cur)
            prval () = fold@(c)
        in
            ()
        end
    | @CCons(_, _, _, _, rest) => let
            val () = trim_embeds_at(rest, keep, pinned, cur)
            prval () = fold@(c)
        in
            ()
        end
    | @CEmbed{k}(p, _, doc, _, _, rest) =>
        if retain_embed_position(p, pinned, keep, cur) then let
            val () = trim_embeds_at(rest, keep, pinned, cur)
            prval () = fold@(c)
        in
            ()
        end else let
            val tail = rest
            val () = buf_free(p)
            val () = doc_free(doc)
            val () = free@{k}{0}(c)
            val () = c := tail
        in
            trim_embeds_at(c, keep, pinned, cur)
        end

extern fun cache_pin_path(cache: !Cache, path: &Buf >> _): void
extern fun cache_pin_info(cache: !Cache): Option_vt(EmbeddedSelection)
extern fun selection_info_dispose(info: Option_vt(EmbeddedSelection)): void

fun cache_put_embed_trimmed(
    c: Cache,
    path: Buf,
    mt: EmbedSourceStamp,
    doc: Doc,
    cw: int,
    lh: PxSumNat
): Cache = let
    val n = count_embeds(c, 0)
in
    if ige(n, MAX_EMBED_CACHE_ENTRIES) then let
        var cur: int = 0
        var pinned: Buf = buf_make(0)
        val () = cache_pin_path(c, pinned)
        val keep = isub(isub(MAX_EMBED_CACHE_ENTRIES, 1), if igt(buf_len(pinned), 0) then 1 else 0)
        var c2 = c
        val () = trim_embeds_at(c2, keep, pinned, cur)
        val () = buf_free(pinned)
    in
        CEmbed(path, mt, doc, cw, lh, c2)
    end else
        CEmbed(path, mt, doc, cw, lh, c)
end

fun cache_put_embed(
    c0: Cache,
    path: Buf,
    stamp: EmbedSourceStamp,
    doc: Doc,
    width: int,
    height: PxSumNat
): Cache = let
    var cache: Cache = c0
    val () =
        if ige(count_embeds(cache, 0), MAX_EMBED_CACHE_ENTRIES) then
            work_promote_documents(cache)
        else
            ()
    val owned: Cache = cache
in
    cache_put_embed_trimmed(owned, path, stamp, doc, width, height)
end

datatype PathScan =
      ScanSeek
    | ScanCopy
    | ScanDone

(* One step of the path scan at i0 < b0: the next position lies in (i0, b0]. Seeking, "[[" or
   "(" opens the path; copying, a pipe, hash or closing bracket ends it. *)
fun take_advance{nD1,tD1:nat}{p:nat}{e:int | p < e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    mode: PathScan,
    i0: int(p),
    b0: int(e),
    dst: &Buf >> _
): @(PathScan, [q:int | p < q; q <= e] int(q)) = let
    prval () = doc_bounds(d)
    val c = doc_byte_at(d, i0)
in
    case+ mode of
    | ScanSeek() => let
            val one = (if c = CHAR_LPAREN then ScanCopy() else ScanSeek()): PathScan
        in
            if i0 + 1 < b0 then (
                if c = CHAR_LBRACKET andalso doc_byte_at(d, i0 + 1) = CHAR_LBRACKET then
                    @(ScanCopy(), i0 + 2)
                else
                    @(one, i0 + 1)
            ) else
                @(one, i0 + 1)
        end
    | ScanCopy() =>
        if c = CHAR_PIPE orelse c = CHAR_HASH orelse c = CHAR_RBRACKET orelse c = CHAR_RPAREN then
            @(ScanDone(), b0)
        else let
            val () = buf_push(dst, c)
        in
            @(ScanCopy(), i0 + 1)
        end
    | ScanDone() => @(ScanDone(), i0 + 1)
end

(* A cursor step proven to advance: a dynamic next position is clamped into (p, e]. *)
fun cursor_next{p:nat}{e:int | p < e; e <= SZ_MAX}(
    p: int(p),
    e: int(e),
    next: int
): [q:int | p < q; q <= e] int(q) = let
    val sn = airlock_int(next)
in
    if sn <= p then
        p + 1
    else if sn >= e then
        e
    else
        sn
end

fun take_path_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    mode: PathScan,
    i0: int(p),
    b0: int(e),
    dst: &Buf >> _
): void =
    if i0 < b0 then let
        prval () = doc_bounds(d)
        val nxt = take_advance(d, mode, i0, b0, dst)
    in
        take_path_m(d, nxt.0, nxt.1, b0, dst)
    end else
        ()

fun take_path_run{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    mode: PathScan,
    i0: int,
    b0: int,
    dst: &Buf >> _
): void = let
    val span = span_in(doc_text_len(d), i0, b0)
in
    if span.start >= 0 then
        take_path_m(d, mode, span.start, span.finish, dst)
    else
        ()
end
