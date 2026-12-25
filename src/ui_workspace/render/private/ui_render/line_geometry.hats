staload "data_font/text/font_text_draw.sats"

fn cache_view_release(state: EmbedViewState):<1> void =
    case+ state of
    | ~EmbedViewPending() => ()
    | ~EmbedViewReady(key, geometry) => doc_geometry_dispose(geometry)

fn free_cached_texture(path: Buf, r: !Rend, texture: Tex):<1> void = let
    val () = buf_free(path)
in
    rend_tex_free(r, texture)
end

fn free_cached_document(path: Buf, doc: Doc, left: &PendingWork >> _):<1> void = let
    val () = buf_free(path)
in
    pending_work_join(left, doc_free(doc))
end

(* The images' textures go with the renderer, which the cache does not outlive by a frame. *)
fun texts_free{n:nat} .<n>. (list: TextList(n)):<1> void =
    case+ list of
    | ~TextNil() => ()
    | ~TextCons(p, _, rest) => let
            val () = buf_free(p)
        in
            texts_free(rest)
        end

fun embeds_free{n:nat} .<n>. (list: EmbedList(n), left: &PendingWork >> _):<1> void =
    case+ list of
    | ~EmbedNil() => ()
    | ~EmbedCons(p, _, doc, _, _, rest) => let
            val () = free_cached_document(p, doc, left)
        in
            embeds_free(rest, left)
        end

fun selections_free{n:nat} .<n>. (list: SelectList(n)):<1> void =
    case+ list of
    | ~SelectNil() => ()
    | ~SelectCons(_, path, rest) => let
            val () = buf_free(path)
        in
            selections_free(rest)
        end

fun views_free{n:nat} .<n>. (list: ViewList(n)):<1> void =
    case+ list of
    | ~ViewNil() => ()
    | ~ViewCons(path, stamp, state, rest) => let
            val () = buf_free(path)
            val () = cache_view_release(state)
        in
            views_free(rest)
        end

fun work_free{n:nat} .<n>. (list: WorkList(n)):<1> void =
    case+ list of
    | ~WorkNil() => ()
    | ~WorkCons(state, pins, rest) => let
            val () = work_pins_free(pins)
        in
            work_free(rest)
        end

fn report_free(x: RenderReport):<1> void =
    case+ x of
    | ~ReportImageLoad(outcome, path) => buf_free(path)
    | ~ReportImageNoTexture() => ()
    | ~ReportImageSizeOver(node, height) => ()
    | ~ReportViewNodeCount() => ()
    | ~ReportViewerFailed(path) => buf_free(path)

fun reports_free_walk{n:nat} .<n>. (xs: RenderReportList(n)):<1> void =
    case+ xs of
    | ~ReportsNil() => ()
    | ~ReportsCons(x, rest) => let
            val () = report_free(x)
        in
            reports_free_walk(rest)
        end

implement render_reports_free{n}(xs) = reports_free_walk(xs)

(* rest in front of done, its order turned: the newest-first list comes out oldest first. *)
fun reports_reverse{n,m:nat} .<n>. (
    rest: RenderReportList(n),
    done: RenderReportList(m)
):<> RenderReportList(n + m) =
    case+ rest of
    | ~ReportsNil() => done
    | ~ReportsCons(x, more) => reports_reverse(more, ReportsCons(x, done))

fn cache_report(c: &Cache >> _, x: RenderReport):<!wrt> void = let
    val held = c.reports
in
    c.reports := ReportsCons(x, held)
end

implement cache_reports_take(c) = let
    val held = c.reports
    val () = c.reports := ReportsNil()
in
    reports_reverse(held, ReportsNil())
end

fn cache_doc_work_add(c: &Cache >> _, work: PendingWork):<!wrt> void =
    pending_work_join(c.doc_work, work)

implement cache_doc_work_take(c) = pending_work_take(c.doc_work)

implement cache_empty() =
    @{
        texts = TextNil(),
        embeds = EmbedNil(),
        selections = SelectNil(),
        views = ViewNil(),
        work = WorkNil(),
        memo = MemoNil(),
        reports = ReportsNil(),
        doc_work = pending_work_none()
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
    val () = embeds_free(embeds, c.doc_work)
    val () = selections_free(selections)
    val () = views_free(views)
    val () = work_free(work)
in
    memo_free(memo)
end

implement cache_textures_gone(c) = let
    val () = texts_free(c.texts)
in
    c.texts := TextNil()
end

implement cache_free(c) = let
    val @{
        texts = texts,
        embeds = embeds,
        selections = selections,
        views = views,
        work = work,
        memo = memo,
        reports = reports,
        doc_work = doc_work
    } = c
    var left: PendingWork = doc_work
    val () = render_reports_free(reports)
    val () = texts_free(texts)
    val () = embeds_free(embeds, left)
    val () = selections_free(selections)
    val () = views_free(views)
    val () = work_free(work)
    val () = memo_free(memo)
in
    left
end

(* What stands for an image nothing is loaded of yet. *)
fn texture_not_loaded():<> HeldTexture =
    @{stamp = embedded_source_absent(), tex = tex_none(), w = ~1, h = ~1, seen = 0LL}

(* The loaded image of path, marked as looked up in the frame of now; texture_not_loaded when there
   is none. *)
fun textures_find{n:nat} .<n>. (list: !TextList(n), path: !Buf, now: Instant):<1> HeldTexture =
    case+ list of
    | TextNil() => texture_not_loaded()
    | @TextCons(p, held, rest) =>
        if buffer_equal_from(p, path, 0) then let
            val () = held.seen := now
            val found = held
            prval () = fold@(list)
        in
            found
        end else let
            val found = textures_find(rest, path, now)
            prval () = fold@(list)
        in
            found
        end

(* Unlinks the image of path and frees its texture. *)
fun textures_drop{n:nat} .<n>. (
    list: &TextList(n) >> [m:nat] TextList(m),
    r: !Rend,
    path: !Buf
):<1> void =
    case+ list of
    | TextNil() => ()
    | @TextCons{k}(p, held, rest) =>
        if buffer_equal_from(p, path, 0) then let
            val tail = rest
            val () = free_cached_texture(p, r, held.tex)
            val () = free@{k}{0}(list)
            val () = list := tail
        in
            ()
        end else let
            val () = textures_drop(rest, r, path)
            prval () = fold@(list)
        in
            ()
        end

#define MAX_HELD_TEXTURES 48

(* How many more images than those looked up in the frame of now may be held. *)
fun textures_room{n,k:nat} .<n>. (list: !TextList(n), room: int(k), now: Instant):<> natLte(k) =
    case+ list of
    | TextNil() => room
    | TextCons(_, held, rest) =>
        if room = 0 then
            room
        else if held.seen = now then
            textures_room(rest, room - 1, now)
        else
            textures_room(rest, room, now)

(* Keeps every image looked up in the frame of now (the frame may have queued its texture, and would
   load it again) and the newest left others; the rest are freed. *)
fun textures_trim{n,k:nat} .<n>. (
    list: &TextList(n) >> [m:nat] TextList(m),
    r: !Rend,
    left: int(k),
    now: Instant
):<1> void =
    case+ list of
    | TextNil() => ()
    | @TextCons{t}(p, held, rest) =>
        if held.seen = now then let
            val () = textures_trim(rest, r, left, now)
            prval () = fold@(list)
        in
            ()
        end else if left > 0 then let
            val () = textures_trim(rest, r, left - 1, now)
            prval () = fold@(list)
        in
            ()
        end else let
            val tail = rest
            val () = free_cached_texture(p, r, held.tex)
            val () = free@{t}{0}(list)
            val () = list := tail
        in
            textures_trim(list, r, 0, now)
        end

(* At most MAX_HELD_TEXTURES images are held, or as many as one frame looks up. *)
fn cache_put_texture(c: &Cache >> _, r: !Rend, path: Buf, held: HeldTexture):<1> void = let
    val room = textures_room(c.texts, MAX_HELD_TEXTURES - 1, held.seen)
    val () = textures_trim(c.texts, r, room, held.seen)
in
    c.texts := TextCons(path, held, c.texts)
end

#define MAX_EMBED_CACHE_ENTRIES 48

(* Unlinks embed entries of path in place: a current one is returned, stale ones are freed, their
   work added to left. *)
fun embeds_take_at{n:nat} .<n>. (
    list: &EmbedList(n) >> [m:nat] EmbedList(m),
    path: !Buf,
    cur_mt: EmbedSourceStamp,
    left: &PendingWork >> _
):<1> Option_vt(Doc) =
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
                val () = pending_work_join(left, doc_free(found))
            in
                embeds_take_at(list, path, cur_mt, left)
            end
        end else let
            val r = embeds_take_at(rest, path, cur_mt, left)
            prval () = fold@(list)
        in
            r
        end

fn cache_take_embed(c: &Cache >> _, path: !Buf, cur_mt: EmbedSourceStamp):<1> Option_vt(Doc) =
    embeds_take_at(c.embeds, path, cur_mt, c.doc_work)

(* clamp: a list of SZ_MAX documents cannot be held in memory; the count stops there *)
fun count_embeds{n:nat}{a:nat | a <= SZ_MAX} .<n>. (
    list: !EmbedList(n),
    acc: int(a)
):<> [r:nat | r <= SZ_MAX] int(r) =
    case+ list of
    | EmbedNil() => acc
    | EmbedCons(_, _, _, _, _, rest) =>
        if acc < SZ_MAX_VALUE then
            count_embeds(rest, acc + 1)
        else
            acc

(* position: the embeds kept so far, at most keep. *)
fn retain_embed_position{k:nat | k <= 47}(
    path: !Buf,
    pinned: !Buf,
    keep: int(k),
    position: &natLte(k) >> _
):<1> bool =
    if buf_len(pinned) > 0 andalso buffer_equal_from(path, pinned, 0) then
        true
    else if position < keep then let
        val () = position := position + 1
    in
        true
    end else
        false

(* Keeps the pinned embed and the first keep others; frees the remaining embeds in place. *)
fun trim_embeds_at{n,k:nat | k <= 47} .<n>. (
    list: &EmbedList(n) >> [m:nat] EmbedList(m),
    keep: int(k),
    pinned: !Buf,
    cur: &natLte(k) >> _,
    left: &PendingWork >> _
):<1> void =
    case+ list of
    | EmbedNil() => ()
    | @EmbedCons{k}(p, _, doc, _, _, rest) =>
        if retain_embed_position(p, pinned, keep, cur) then let
            val () = trim_embeds_at(rest, keep, pinned, cur, left)
            prval () = fold@(list)
        in
            ()
        end else let
            val tail = rest
            val () = buf_free(p)
            val () = pending_work_join(left, doc_free(doc))
            val () = free@{k}{0}(list)
            val () = list := tail
        in
            trim_embeds_at(list, keep, pinned, cur, left)
        end

extern fun cache_pin_path(cache: !Cache, path: &Buf >> _):<1> void
extern fun cache_pin_info(cache: !Cache):<> Option_vt(EmbeddedSelection)
extern fun selection_info_dispose(info: Option_vt(EmbeddedSelection)):<> void

(* The embeds a trim keeps besides the pinned one, with room left for the embed being stored. *)
fn embeds_kept(pinned: !Buf):<> natLte(47) =
    if buf_len(pinned) > 0 then
        MAX_EMBED_CACHE_ENTRIES - 2
    else
        MAX_EMBED_CACHE_ENTRIES - 1

fn cache_put_embed_trimmed(
    c: &Cache >> _,
    path: Buf,
    mt: EmbedSourceStamp,
    doc: Doc,
    cw: PxNat,
    lh: PxSumNat
):<1> void = let
    val n = count_embeds(c.embeds, 0)
    val () =
        if n >= MAX_EMBED_CACHE_ENTRIES then let
            var pinned: Buf = buf_make(0)
            val () = cache_pin_path(c, pinned)
            val [k:int] keep = embeds_kept(pinned)
            var cur: natLte(k) = 0
            val () = trim_embeds_at(c.embeds, keep, pinned, cur, c.doc_work)
        in
            buf_free(pinned)
        end else
            ()
in
    c.embeds := EmbedCons(path, mt, doc, cw, lh, c.embeds)
end

fn cache_put_embed(
    cache: &Cache >> _,
    path: Buf,
    stamp: EmbedSourceStamp,
    doc: Doc,
    width: PxNat,
    height: PxSumNat
):<1> void = let
    val () =
        if count_embeds(cache.embeds, 0) >= MAX_EMBED_CACHE_ENTRIES then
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
fn take_advance{nD1,tD1:nat}{p:nat}{e:int | p < e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    mode: PathScan,
    i0: int(p),
    b0: int(e),
    dst: &Buf >> _
):<1> @(PathScan, [q:int | p < q; q <= e] int(q)) = let
    prval () = doc_bounds(d)
    val c = doc_byte_at(d, i0)
in
    case+ mode of
    | ScanSeek() => let
            val one = (if c = CHAR_LPAREN then ScanCopy() else ScanSeek()): PathScan
        in
            if i0 + 1 >= b0 then
                @(one, i0 + 1)
            else if c = CHAR_LBRACKET andalso doc_byte_at(d, i0 + 1) = CHAR_LBRACKET then
                @(ScanCopy(), i0 + 2)
            else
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

fun take_path_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    mode: PathScan,
    i0: int(p),
    b0: int(e),
    dst: &Buf >> _
):<1> void =
    if i0 < b0 then let
        prval () = doc_bounds(d)
        val nxt = take_advance(d, mode, i0, b0, dst)
    in
        take_path_m(d, nxt.0, nxt.1, b0, dst)
    end else
        ()

fn take_path_run{nD1,tD1:nat}{i,b:int}(
    d: !DocOf(nD1, tD1),
    mode: PathScan,
    i0: int(i),
    b0: int(b),
    dst: &Buf >> _
):<1> void = let
    val span = span_in(doc_text_len(d), i0, b0)
in
    if span.start >= 0 then
        take_path_m(d, mode, span.start, span.finish, dst)
    else
        ()
end
