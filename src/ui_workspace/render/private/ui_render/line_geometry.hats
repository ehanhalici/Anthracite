staload "ui_workspace/text/ui_text_engine.sats"

staload "data_font/text/font_text_draw.sats"

fun iand(a: int, n: int): int = anth_iand(a, n)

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

fun texts_free{n:nat} .<n>. (list: TextList(n)): void =
    case+ list of
    | ~TextNil() => ()
    | ~TextCons(p, t, _, _, rest) => let
            val () = free_cached_texture(p, t)
        in
            texts_free(rest)
        end

fun embeds_free{n:nat} .<n>. (list: EmbedList(n)): void =
    case+ list of
    | ~EmbedNil() => ()
    | ~EmbedCons(p, _, doc, _, _, rest) => let
            val () = free_cached_document(p, doc)
        in
            embeds_free(rest)
        end

fun selections_free{n:nat} .<n>. (list: SelectList(n)): void =
    case+ list of
    | ~SelectNil() => ()
    | ~SelectCons(_, path, rest) => let
            val () = buf_free(path)
        in
            selections_free(rest)
        end

fun views_free{n:nat} .<n>. (list: ViewList(n)): void =
    case+ list of
    | ~ViewNil() => ()
    | ~ViewCons(path, stamp, state, rest) => let
            val () = buf_free(path)
            val () = cache_view_release(state)
        in
            views_free(rest)
        end

fun work_free{n:nat} .<n>. (list: WorkList(n)): void =
    case+ list of
    | ~WorkNil() => ()
    | ~WorkCons(state, pins, rest) => let
            val () = work_pins_free(pins)
        in
            work_free(rest)
        end

implement cache_empty() =
    @{
        texts = TextNil(),
        embeds = EmbedNil(),
        selections = SelectNil(),
        views = ViewNil(),
        work = WorkNil(),
        memo = MemoNil()
    }

implement cache_reset(c) = let
    val texts = c.texts
    val () = c.texts := TextNil()
    val embeds = c.embeds
    val () = c.embeds := EmbedNil()
    val selections = c.selections
    val () = c.selections := SelectNil()
    val views = c.views
    val () = c.views := ViewNil()
    val work = c.work
    val () = c.work := WorkNil()
    val memo = cache_memo_take(c)
    val () = texts_free(texts)
    val () = embeds_free(embeds)
    val () = selections_free(selections)
    val () = views_free(views)
    val () = work_free(work)
in
    memo_free(memo)
end

implement cache_free(c) = let
    val @{
        texts = texts,
        embeds = embeds,
        selections = selections,
        views = views,
        work = work,
        memo = memo
    } = c
    val () = texts_free(texts)
    val () = embeds_free(embeds)
    val () = selections_free(selections)
    val () = views_free(views)
    val () = work_free(work)
in
    memo_free(memo)
end

(* Texture entry of path: a read-only walk (the cache is not rebuilt). *)
fun texts_lookup{n:nat} .<n>. (
    list: !TextList(n),
    path: !Buf,
    tex: &uint >> _,
    w: &int >> _,
    h: &int >> _,
    hit: &Toggle >> _
): void =
    case+ list of
    | TextNil() => hit := Off
    | TextCons(p, t, iw, ih, rest) =>
        if buffer_equal_from(p, path, 0) then
            (tex := t; w := iw; h := ih; hit := On)
        else
            texts_lookup(rest, path, tex, w, h, hit)

fun cache_lookup(
    c: !Cache,
    path: !Buf,
    tex: &uint >> _,
    w: &int >> _,
    h: &int >> _,
    hit: &Toggle >> _
): void = texts_lookup(c.texts, path, tex, w, h, hit)

fun cache_put(c: &Cache >> _, path: Buf, tex: uint, w: int, h: int): void =
    c.texts := TextCons(path, tex, w, h, c.texts)

#define MAX_EMBED_CACHE_ENTRIES 48

(* Unlinks embed entries of path in place: a current one is returned, stale ones are freed. *)
fun embeds_take_at{n:nat} .<n>. (
    list: &EmbedList(n) >> [m:nat] EmbedList(m),
    path: !Buf,
    cur_mt: EmbedSourceStamp
): Option_vt(Doc) =
    case+ list of
    | EmbedNil() => None_vt()
    | @EmbedCons{k}(p, mt, doc, _, _, rest) =>
        if buffer_equal_from(p, path, 0) then let
            val current = embedded_source_equal(mt, cur_mt)
            val tail = rest
            val found = doc
            val () = buf_free(p)
            val () = free@{k}{0}(list)
            val () = list := tail
        in
            if current then
                Some_vt(found)
            else let
                val () = doc_free(found)
            in
                embeds_take_at(list, path, cur_mt)
            end
        end else let
            val r = embeds_take_at(rest, path, cur_mt)
            prval () = fold@(list)
        in
            r
        end

fun cache_take_embed(c: &Cache >> _, path: !Buf, cur_mt: EmbedSourceStamp): Option_vt(Doc) =
    embeds_take_at(c.embeds, path, cur_mt)

fun count_embeds{n:nat} .<n>. (list: !EmbedList(n), acc: int): int =
    case+ list of
    | EmbedNil() => acc
    | EmbedCons(_, _, _, _, _, rest) => count_embeds(rest, iadd(acc, 1))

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
    list: &EmbedList(n) >> [m:nat] EmbedList(m),
    keep: int,
    pinned: !Buf,
    cur: &int >> _
): void =
    case+ list of
    | EmbedNil() => ()
    | @EmbedCons{k}(p, _, doc, _, _, rest) =>
        if retain_embed_position(p, pinned, keep, cur) then let
            val () = trim_embeds_at(rest, keep, pinned, cur)
            prval () = fold@(list)
        in
            ()
        end else let
            val tail = rest
            val () = buf_free(p)
            val () = doc_free(doc)
            val () = free@{k}{0}(list)
            val () = list := tail
        in
            trim_embeds_at(list, keep, pinned, cur)
        end

extern fun cache_pin_path(cache: !Cache, path: &Buf >> _): void
extern fun cache_pin_info(cache: !Cache): Option_vt(EmbeddedSelection)
extern fun selection_info_dispose(info: Option_vt(EmbeddedSelection)): void

fun cache_put_embed_trimmed(
    c: &Cache >> _,
    path: Buf,
    mt: EmbedSourceStamp,
    doc: Doc,
    cw: int,
    lh: PxSumNat
): void = let
    val n = count_embeds(c.embeds, 0)
    val () =
        if ige(n, MAX_EMBED_CACHE_ENTRIES) then let
            var cur: int = 0
            var pinned: Buf = buf_make(0)
            val () = cache_pin_path(c, pinned)
            val keep =
                isub(isub(MAX_EMBED_CACHE_ENTRIES, 1), if igt(buf_len(pinned), 0) then 1 else 0)
            val () = trim_embeds_at(c.embeds, keep, pinned, cur)
        in
            buf_free(pinned)
        end else
            ()
in
    c.embeds := EmbedCons(path, mt, doc, cw, lh, c.embeds)
end

fun cache_put_embed(
    cache: &Cache >> _,
    path: Buf,
    stamp: EmbedSourceStamp,
    doc: Doc,
    width: int,
    height: PxSumNat
): void = let
    val () =
        if ige(count_embeds(cache.embeds, 0), MAX_EMBED_CACHE_ENTRIES) then
            work_promote_documents(cache)
        else
            ()
in
    cache_put_embed_trimmed(cache, path, stamp, doc, width, height)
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
