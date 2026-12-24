#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "mem.sats"
staload "gfx/gfx.sats"
staload "data_font/resources/font.sats"
staload "data_ast/document/doc.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/render/ui_render.sats"
staload "ui_workspace/application/render_effects.sats"
staload "ingress/watch.sats"
staload "os/changes.sats"
staload "os/diag.sats"
staload "core_runtime/document_log.sats"
staload "core_runtime/work_publish.sats"
staload "data_image/img_common.sats"
staload "data_image/image.sats"

(* A flag (a stat, an image sniff) is kept as the exists field of a stamp. *)
fun flag_stamp(on: bool): SourceStamp =
    @{
        exists = on,
        seconds = 0LL,
        nanoseconds = 0,
        length = 0LL,
        device = 0ULL,
        inode = 0ULL,
        shadow = false
    }

fun head_is_image(file: FileRead): bool =
    case+ file of
    | ~FileBytes(h) => let
            val image = image_signature(h)
            val () = buf_free(h)
        in
            image
        end
    | ~FileMissing() => false
    | ~FileRejected(e) => let
            val () = ingress_reject("image_head", e, "not_image")
        in
            false
        end

fun stat_flag(r: StatRead): bool = let
    val found = stat_exists(r)
    val () = stat_read_free(r)
in
    found
end

(* The answer to the request a key stands for. *)
fun answer_stamp_slot(pf: !Ingress | a: !Buf): MemoSlot = let
    val r = ingress_answer(pf | NeedSourceStamp(need_path_of(a)))
    val @(stamp, path) = answer_source_stamp_at(r)
    val () = buf_free(path)
in
    SlotFlat(stamp)
end

fun answer_note_slot(pf: !Ingress | a: !Buf): MemoSlot = let
    val note = answer_note(ingress_answer(pf | NeedNote(need_path_of(a))))
    val () = embedded_note_log(buffer_c_string(a), note)
in
    SlotNote(note)
end

fun answer_file_slot(pf: !Ingress | a: !Buf): MemoSlot = let
    val r = ingress_answer(pf | NeedFile(need_path_of(a), IMAGE_MAX_FILE_BYTES))
in
    SlotFile(answer_file(r))
end

(* The first four bytes tell an image. *)
fun answer_head_slot(pf: !Ingress | a: !Buf): MemoSlot = let
    val r = ingress_answer(pf | NeedHead(need_path_of(a), 4))
in
    SlotFlat(flag_stamp(head_is_image(answer_head(r))))
end

fun answer_stat_slot(pf: !Ingress | a: !Buf): MemoSlot = let
    val r = ingress_answer(pf | NeedStat(need_path_of(a)))
in
    SlotFlat(flag_stamp(stat_flag(answer_stat(r))))
end

(* The search behind the answer a slot holds, whole when it holds none. *)
fun slot_search(slot: !MemoSlot): PathSearch =
    case+ slot of
    | SlotPath(_, search) => search
    | SlotAsked() => PathSearchWhole()
    | SlotFlat(_) => PathSearchWhole()
    | SlotNote(_) => PathSearchWhole()
    | SlotFile(_) => PathSearchWhole()

(* before: the search behind the answer this one replaces. *)
fun link_cut_told(before: PathSearch, e: IngressError): void =
    case+ before of
    | PathSearchWhole() => ingress_link_cut(e)
    | PathSearchCut() => ()

fun answer_resolve_slot(pf: !Ingress | a: !Buf, b: !Buf, before: PathSearch): MemoSlot =
    case+ ingress_answer(pf | NeedResolve(need_path_of(a), need_path_of(b))) of
    | ~AnswerResolve(path) => SlotPath(Some_vt(path), PathSearchWhole())
    | ~AnswerResolveCut(path, e) => let
            val () = link_cut_told(before, e)
        in
            SlotPath(Some_vt(path), PathSearchCut())
        end
    | ~AnswerResolveUntold(e) => let
            val () = link_cut_told(before, e)
        in
            SlotPath(None_vt(), PathSearchCut())
        end

fun answer_media_slot(pf: !Ingress | a: !Buf, b: !Buf, folder: string): MemoSlot = let
    val r = ingress_answer(pf | NeedMedia(need_path_of(a), folder, need_path_of(b)))
in
    SlotPath(answer_media(r), PathSearchWhole())
end

(* held: the slot the answer goes to. *)
fun answer_key(pf: !Ingress | key: !MemoKey, held: !MemoSlot): MemoSlot =
    case+ key of
    | MemoKey(kind, a, b) =>
        case+ kind of
        | MemoStamp() => answer_stamp_slot(pf | a)
        | MemoNote() => answer_note_slot(pf | a)
        | MemoFile() => answer_file_slot(pf | a)
        | MemoHead() => answer_head_slot(pf | a)
        | MemoStat() => answer_stat_slot(pf | a)
        | MemoResolve() => answer_resolve_slot(pf | a, b, slot_search(held))
        | MemoInAttachments() => answer_media_slot(pf | a, b, "attachments/")
        | MemoInAssets() => answer_media_slot(pf | a, b, "assets/")
        | MemoInImages() => answer_media_slot(pf | a, b, "images/")

fun answer_into(pf: !Ingress | key: !MemoKey, slot: &MemoSlot >> _): void = let
    val fresh = answer_key(pf | key, slot)
    val old = slot
    val () = memo_slot_free(old)
in
    slot := fresh
end

(* A note or a file is read once and taken. *)
fun is_taken_kind(kind: MemoKind): bool =
    case+ kind of
    | MemoNote() => true
    | MemoFile() => true
    | MemoStamp() => false
    | MemoHead() => false
    | MemoStat() => false
    | MemoResolve() => false
    | MemoInAttachments() => false
    | MemoInAssets() => false
    | MemoInImages() => false

(* A taken kind is not asked again while its answer is held. *)
fun held(key: !MemoKey, slot: !MemoSlot): bool =
    case+ key of
    | MemoKey(kind, a, b) =>
        is_taken_kind(kind)
            andalso (
                case+ slot of
                | SlotNote(note) => true
                | SlotFile(file) => true
                | SlotAsked() => false
                | SlotFlat(stamp) => false
                | SlotPath(found, _) => false
            )

fun is_asked(slot: !MemoSlot): bool =
    case+ slot of
    | SlotAsked() => true
    | SlotFlat(stamp) => false
    | SlotPath(found, _) => false
    | SlotNote(note) => false
    | SlotFile(file) => false

(* changed: something told that files changed, so even a held note or file is read again. *)
fun refresh_walk{n:nat} .<n>. (
    pf: !Ingress | m: &MemoList(n) >> [k:nat | k <= n] MemoList(k),
    changed: bool
): void =
    case+ m of
    | MemoNil() => ()
    | @MemoCons{k}(key, slot, used, rest) =>
        if not(used) then let
            val tail = rest
            val old_key = key
            val old_slot = slot
            val () = free@{k}{0}(m)
            val () = m := tail
            val () = memo_key_free(old_key)
            val () = memo_slot_free(old_slot)
        in
            refresh_walk(pf | m, changed)
        end else let
            val kept = held(key, slot)
            val () =
                if kept andalso not(changed) then
                    ()
                else
                    answer_into(pf | key, slot)
            val () = used := false
            val () = refresh_walk(pf | rest, changed)
            prval () = fold@(m)
        in
            ()
        end

fun answer_walk{n:nat} .<n>. (pf: !Ingress | m: !MemoList(n)): void =
    case+ m of
    | MemoNil() => ()
    | @MemoCons(key, slot, used, rest) => let
            val () =
                if is_asked(slot) then
                    answer_into(pf | key, slot)
                else
                    ()
            val () = answer_walk(pf | rest)
            prval () = fold@(m)
        in
            ()
        end

fun refresh_memo(pf: !Ingress | cache: &Cache >> _, changed: bool): void = let
    var m: Memo = cache_memo_take(cache)
    val () = refresh_walk(pf | m, changed)
    val () = cache_memo_put(cache, m)
in
    ()
end

implement render_refresh(pf | cache) = refresh_memo(pf | cache, false)

implement render_refresh_changed(pf | cache) = refresh_memo(pf | cache, true)

(* The kinds whose answer comes from the note or file at the key's path: its unsaved copy
   stands for it (the resolution kinds look at names only). *)
fun reads_a_note(kind: MemoKind): bool =
    case+ kind of
    | MemoStamp() => true
    | MemoNote() => true
    | MemoFile() => true
    | MemoHead() => true
    | MemoStat() => true
    | MemoResolve() => false
    | MemoInAttachments() => false
    | MemoInAssets() => false
    | MemoInImages() => false

fun copy_changed{n:nat} .<n>. (path: !Buf, xs: !Changes(n)): bool =
    case+ xs of
    | ChangesNil() => false
    | ChangesCons(p, rest) => ingress_copy_of(path, p) orelse copy_changed(path, rest)

fun copies_walk{m,n,a:nat | a + m <= MEMO_MAX} .<m>. (
    pf: !Ingress | memo: !MemoList(m),
    xs: !Changes(n),
    lost: bool,
    asked: int(a)
): [r:nat | r <= a + m] int(r) =
    case+ memo of
    | MemoNil() => asked
    | @MemoCons(key, slot, used, rest) => let
            val hit = (
                case+ key of
                | MemoKey(kind, a, b) =>
                    reads_a_note(kind) andalso (lost orelse copy_changed(a, xs))
            ): bool
            val () = if hit then answer_into(pf | key, slot) else ()
            val r = (
                if hit then
                    copies_walk(pf | rest, xs, lost, asked + 1)
                else
                    copies_walk(pf | rest, xs, lost, asked)
            ): [r:nat | r <= a + m] int(r)
            prval () = fold@(memo)
        in
            r
        end

implement render_copies_changed(pf | cache, xs, lost) = let
    var m: Memo = cache_memo_take(cache)
    val () = memo_bounded(m)
    val asked = copies_walk(pf | m, xs, lost, 0)
    val () = cache_memo_put(cache, m)
in
    asked
end

implement render_memo_count(cache) = let
    var m: Memo = cache_memo_take(cache)
    val count = memo_count(m)
    val () = cache_memo_put(cache, m)
in
    count
end

implement render_embed_view_count(cache) = cache_embed_view_count(cache)

fun answer_asked(pf: !Ingress | cache: &Cache >> _): void = let
    var m: Memo = cache_memo_take(cache)
    val () = answer_walk(pf | m)
    val () = cache_memo_put(cache, m)
in
    ()
end

(* A cache that asked nothing is not touched (this runs after every event). *)
implement render_answer(pf | cache) =
    if cache_memo_unanswered(cache) then
        answer_asked(pf | cache)
    else
        ()

implement render_settle(pf | cache) = let
    val pending = cache_memo_unanswered(cache)
    val () = if pending then answer_asked(pf | cache) else ()
in
    pending
end

(* dst gets path too. *)
fun link_told(path: Buf, dst: &Buf >> _): LinkAnswer = let
    val () = buffer_append_all(dst, path)
    val () = buf_free(path)
in
    LinkTold()
end

implement render_resolve(pf | vault, rel, dst) =
    case+ ingress_answer(pf | NeedResolve(need_path_of(vault), need_path_of(rel))) of
    | ~AnswerResolve(path) => link_told(path, dst)
    | ~AnswerResolveCut(path, e) => let
            val () = ingress_link_cut(e)
        in
            link_told(path, dst)
        end
    | ~AnswerResolveUntold(e) => let
            val () = ingress_link_cut(e)
            val () = buffer_preserve(dst)
        in
            LinkUntold()
        end

implement render_embed_navigation(pf | cache, vault, path, anchor) = let
    val first = cache_embed_navigation(cache, vault, path, anchor)
in
    if render_settle(pf | cache) then
        cache_embed_navigation(cache, vault, path, anchor)
    else
        first
end

macdef RENDER_PREPARE_PASSES = 64

fun prepare_walk{nD1,tD1:nat}{n:nat} .<n>. (
    pf: !Ingress | left: int(n),
    f: !Font,
    d: !DocOf(nD1, tD1),
    cache: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    width: PxNat,
    mode: ViewMode
): DocPx = let
    val height = prepare_document_layout(f, d, cache, r, vault, lh, width, mode)
in
    if left = 0 then
        height
    else if render_settle(pf | cache) then
        prepare_walk(pf | left - 1, f, d, cache, r, vault, lh, width, mode)
    else
        height
end

(* What the passes of a prepare reported: an image load is logged (as img_load logged it during
   the passes before); the rest is dropped, as these callers' caches dropped it. *)
fn prepare_report_log(x: RenderReport): void =
    case+ x of
    | ~ReportImageLoad(outcome, path) => let
            val () = image_outcome_log(outcome, buffer_c_string(path))
        in
            buf_free(path)
        end
    | ~ReportImageNoTexture() => ()
    | ~ReportImageSizeOver(node, height) => ()
    | ~ReportViewNodeCount() => ()
    | ~ReportViewerFailed(path) => buf_free(path)

fun prepare_reports_log{n:nat} .<n>. (xs: RenderReportList(n)): void =
    case+ xs of
    | ~ReportsNil() => ()
    | ~ReportsCons(x, rest) => let
            val () = prepare_report_log(x)
        in
            prepare_reports_log(rest)
        end

implement render_prepare(pf | f, d, cache, r, vault, lh, width, mode) = let
    val () = render_refresh(pf | cache)
    val height = prepare_walk(pf | RENDER_PREPARE_PASSES, f, d, cache, r, vault, lh, width, mode)
    val () = doc_work_publish(d)
    val () = pending_work_publish(cache_doc_work_take(cache))
    val () = prepare_reports_log(cache_reports_take(cache))
in
    height
end

(* The line of a load that stored nothing. *)
fn image_failed(why: string, path: string): void =
    log_error_at(SOURCE_FILE, SOURCE_LINE, "IMAGE", why, path)

fn image_rejected_for(why: RejectLine, path: string): void = let
    val () = println!(decode_reject_line(why))
in
    image_failed("decode failed", path)
end

implement image_outcome_log(o, path) =
    case+ o of
    | OutcomeStored() => log_info_at(SOURCE_FILE, SOURCE_LINE, "IMAGE", "loaded successfully", path)
    | OutcomeUnread() => image_failed("file open/read failed", path)
    | OutcomeRejected() => image_failed("decode failed", path)
    | OutcomeRejectedBmpHeader() => image_rejected_for(LineBmpHeader(), path)
    | OutcomeRejectedPngStream() => image_rejected_for(LinePngStream(), path)

implement image_selftest_log(t) = let
    val () = image_outcome_log(t.png_load, "selftest.png")
    val () = image_outcome_log(t.missing_load, "nonexistent.png")
    val () = image_outcome_log(t.bmp_load, "selftest.bmp")
in
    image_outcome_log(t.jpg_load, "selftest.jpg")
end

fn render_report_print(x: RenderReport): void =
    case+ x of
    | ~ReportImageLoad(outcome, path) => let
            val () = image_outcome_log(outcome, buffer_c_string(path))
        in
            buf_free(path)
        end
    | ~ReportImageNoTexture() => println!("event=image_upload status=failed reason=no_texture")
    | ~ReportImageSizeOver(node, height) => println!(
            "event=",
            "image_size",
            " status=rejected reason=",
            "requested_over_px_max",
            " node=",
            node,
            " height=",
            height
        )
    | ~ReportViewNodeCount() =>
        println!("event=view_geometry status=rejected reason=node_count_changed")
    | ~ReportViewerFailed(path) => let
            val () = log_warn_at(
                "src/ui_workspace/render/ui_render.dats",
                1108,
                "VIEWER",
                "Gorsel yuklenemedi",
                buffer_c_string(path)
            )
        in
            buf_free(path)
        end

fun reports_print{n:nat} .<n>. (xs: RenderReportList(n)): void =
    case+ xs of
    | ~ReportsNil() => ()
    | ~ReportsCons(x, rest) => let
            val () = render_report_print(x)
        in
            reports_print(rest)
        end

implement render_reports_print(xs) = reports_print(xs)
