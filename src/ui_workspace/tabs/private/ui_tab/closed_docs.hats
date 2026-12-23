(* Closed-tab document cache (see ClosedDocs in ui_tab.sats). Pure ATS2: the file stamps
   it compares are answers to NeedStamp requests (effect/need.sats). *)
macdef CLOSED_DOCS_MAX_ENTRIES = 32
macdef CLOSED_DOCS_BUDGET_BYTES = 268435456
(* The walks over the kept list take one step more than the entry limit, so the limit itself is reached. *)
macdef CLOSED_DOCS_WALK_FUEL = 33
(* Rough resident size of a kept document: text plus rows, analyses, layout. *)
macdef CLOSED_DOC_BYTES_PER_TEXT_BYTE = 16
macdef CLOSED_DOC_TEXT_LIMIT_BYTES = 16777216

fn same_stamp(a: FileStamp, b: FileStamp):<1> bool = file_stamp_same(a, b)

(* A store made with closed_docs_make(false) keeps nothing (the shell read
   ANTHRACITE_TAB_CACHE=0 once, when the application opened). *)
implement closed_docs_make(keep) =
    case+ keep of
    | On() => ClosedNone()
    | Off() => ClosedOff()

fn closed_off(kept: !ClosedDocs):<> bool =
    case+ kept of
    | ClosedOff() => true
    | ClosedNone() => false
    | ClosedKept(_, _, _, _, _) => false

implement closed_docs_on(kept) = not(closed_off(kept))

fun closed_docs_free_walk{n:nat} .<n>. (kept: ClosedDocList(n), left: &PendingWork >> _):<1> void =
    case+ kept of
    | ~ClosedNone() => ()
    | ~ClosedOff() => ()
    | ~ClosedKept(path, stamp, bytes, doc, rest) => let
            val () = buf_free(path)
            val () = pending_work_join(left, doc_free(doc))
        in
            closed_docs_free_walk(rest, left)
        end

implement closed_docs_free(kept) = let
    var left: PendingWork = pending_work_none()
    val () = closed_docs_free_walk(kept, left)
in
    left
end

fun closed_count{n,a:nat | n + a <= 33} .<n>. (
    left: int(n),
    kept: !ClosedDocs,
    acc: int(a)
):<> [c:nat] int(c) =
    if left = 0 then
        acc
    else
        case+ kept of
        | ClosedNone() => acc
        | ClosedOff() => acc
        | ClosedKept(path, stamp, bytes, doc, rest) => closed_count(left - 1, rest, acc + 1)

implement closed_docs_count(kept) = closed_count(CLOSED_DOCS_WALK_FUEL, kept, 0)

fn closed_drop_all(kept: ClosedDocs, left: &PendingWork >> _):<1> ClosedDocs = let
    val () = closed_docs_free_walk(kept, left)
in
    ClosedNone()
end

(* Keeps the first entries while both limits hold (room: the bytes still free); frees the rest
   (in place), their work added to work. *)
fun closed_trim_at{n,c:nat | n + c <= 33} .<n>. (
    left: int(n),
    kept: &ClosedDocs >> _,
    count: int(c),
    max_count: Nat,
    room: intGte(0),
    work: &PendingWork >> _
):<1> void =
    if left = 0 then
        kept := closed_drop_all(kept, work)
    else
        case+ kept of
        | ClosedNone() => ()
        | ClosedOff() => ()
        | @ClosedKept(path, stamp, bytes, doc, rest) =>
            if count >= max_count then let
                prval () = fold@(kept)
            in
                kept := closed_drop_all(kept, work)
            end else if bytes > room then let
                prval () = fold@(kept)
            in
                kept := closed_drop_all(kept, work)
            end else let
                val () = closed_trim_at(left - 1, rest, count + 1, max_count, room - bytes, work)
                prval () = fold@(kept)
            in
                ()
            end

(* Takes the entry for `path` out of the list. *)
fun closed_out{n:nat} .<n>. (
    left: int(n),
    kept: &ClosedDocs >> _,
    path: !Buf
):<1> Option_vt(@(FileStamp, Doc)) =
    if left = 0 then
        None_vt()
    else
        case+ kept of
        | ClosedNone() => None_vt()
        | ClosedOff() => None_vt()
        | @ClosedKept(p, stamp, bytes, doc, rest) =>
            if buffer_equal_from(p, path, 0) then let
                prval () = fold@(kept)
            in
                case+ kept of
                | ~ClosedKept(p2, held, _, found, tail) => let
                        val () = buf_free(p2)
                        val () = kept := tail
                    in
                        Some_vt(@(held, found))
                    end
                | ~ClosedNone() => let
                        val () = kept := ClosedNone()
                    in
                        None_vt()
                    end
                | ~ClosedOff() => let
                        val () = kept := ClosedOff()
                    in
                        None_vt()
                    end
            end else let
                val result = closed_out(left - 1, rest, path)
                prval () = fold@(kept)
            in
                result
            end

(* Removes the entry for `path`; returns its document when the file is unchanged. *)
fn closed_take(
    kept: &ClosedDocs >> _,
    path: !Buf,
    now: FileStamp,
    left: &PendingWork >> _
):<1> Option_vt(Doc) =
    case+ closed_out(CLOSED_DOCS_WALK_FUEL, kept, path) of
    | ~None_vt() => None_vt()
    | ~Some_vt(@(stamp, doc)) =>
        if same_stamp(stamp, now) then
            Some_vt(doc)
        else let
            val () = pending_work_join(left, doc_free(doc))
        in
            None_vt()
        end

implement closed_docs_forget(kept, path) =
    case+ closed_out(CLOSED_DOCS_WALK_FUEL, kept, path) of
    | ~None_vt() => pending_work_none()
    | ~Some_vt(@(_, doc)) => doc_free(doc)

fun closed_own_write{n:nat} .<n>. (kept: !ClosedDocList(n), path: !Buf):<1> Option_vt(FileStamp) =
    case+ kept of
    | ClosedNone() => None_vt()
    | ClosedOff() => None_vt()
    | ClosedKept(p, _, _, doc, rest) =>
        if buffer_equal_from(p, path, 0) then
            doc_own_write_take(doc)
        else
            closed_own_write(rest, path)

implement closed_docs_own_write_take(kept, path) = closed_own_write(kept, path)

fn closed_keep(
    doc: Doc,
    path: !Buf,
    kept: &ClosedDocs >> _,
    stamp: Option_vt(FileStamp),
    left: &PendingWork >> _
):<1> void =
    case+ stamp of
    | ~None_vt() => pending_work_join(left, doc_free(doc))
    | ~Some_vt(stamp) => let
            val text_len = doc_text_len(doc)
            val capped = (
                if text_len < CLOSED_DOC_TEXT_LIMIT_BYTES then
                    text_len
                else
                    CLOSED_DOC_TEXT_LIMIT_BYTES
            ): [c:nat | c <= 16777216] int(c)
            val bytes = capped * CLOSED_DOC_BYTES_PER_TEXT_BYTE
            val stale = closed_take(kept, path, stamp, left)
            val () =
                case+ stale of
                | ~None_vt() => ()
                | ~Some_vt(old) => pending_work_join(left, doc_free(old))
            val () = kept := ClosedKept(buffer_clone(path), stamp, bytes, doc, kept)
        in
            closed_trim_at(
                CLOSED_DOCS_WALK_FUEL,
                kept,
                0,
                CLOSED_DOCS_MAX_ENTRIES,
                CLOSED_DOCS_BUDGET_BYTES,
                left
            )
        end

implement closed_docs_keep(kept, doc, path, a) = let
    var left: PendingWork = pending_work_none()
    val () = closed_keep(doc, path, kept, answer_stamp(a), left)
in
    left
end

implement closed_docs_trim(kept, count, bytes) = let
    var left: PendingWork = pending_work_none()
    val () =
        if bytes >= 0 then
            closed_trim_at(CLOSED_DOCS_WALK_FUEL, kept, 0, count, bytes, left)
        else
            closed_trim_at(CLOSED_DOCS_WALK_FUEL, kept, 0, 0, 0, left)
in
    left
end

fn stamp_of(a: Option_vt(Answer(nk_stamp))):<1> Option_vt(FileStamp) =
    case+ a of
    | ~None_vt() => None_vt()
    | ~Some_vt(x) => answer_stamp(x)

fn stamp_drop(s: Option_vt(FileStamp)):<> void =
    case+ s of
      ~None_vt() => ()
    | ~Some_vt(_) => ()

(* Tab closing as in tabs_drop_saved: a failed save keeps the tab. The stamp of the saved
   file (asked by tabs_keep_plan) names the kept document; its scroll offset is not kept. *)
fn drop_head_kept{n:nat}(
    doc: Doc,
    path: Buf,
    title: Buf,
    rest: TabList(n),
    kept: &ClosedDocs >> _,
    stamp: Option_vt(FileStamp),
    left: &PendingWork >> _
):<1> TabList(n) = let
    val () = closed_keep(doc, path, kept, stamp, left)
    val () = buf_free(path)
    val () = buf_free(title)
in
    rest
end

fun drop_kept_at{n,i:nat} .<n>. (
    ts: &TabList(n) >> [m:nat | m <= n] TabList(m),
    i: int(i),
    kept: &ClosedDocs >> _,
    stamp: Option_vt(FileStamp),
    left: &PendingWork >> _
):<1> void =
    case+ ts of
    | TNil() => stamp_drop(stamp)
    | @TCons(_, _, _, _, rest) =>
        if i = 0 then let
            prval () = fold@(ts)
        in
            case+ ts of
            | ~TCons(doc, path, title, _, tail) =>
                ts := drop_head_kept(doc, path, title, tail, kept, stamp, left)
            | ~TNil() => let
                    val () = ts := TNil()
                in
                    stamp_drop(stamp)
                end
        end else let
            val () = drop_kept_at(rest, i - 1, kept, stamp, left)
            prval () = fold@(ts)
        in
            ()
        end

implement tabs_keep_plan(ts, i, saved, image, kept) = let
    val off = closed_off(kept)
in
    if not(saved) orelse image orelse off then
        None_vt()
    else let
        implement tab_get$work<Option_vt(Need(nk_stamp))> (doc, path, title, scroll) =
            Some_vt(NeedStamp(need_path_of(path)))

        implement tab_get$none<Option_vt(Need(nk_stamp))> () = None_vt()
    in
        tabs_get<Option_vt(Need(nk_stamp))>(ts, i)
    end
end

implement tabs_drop_kept_saved(ts, i, saved, kept, stamp, left) =
    case+ saved of
    | Off() => let
            val () =
                case+ stamp of
                  ~None_vt() => ()
                | ~Some_vt(a) => answer_free(a)
        in
            ts
        end
    | On() =>
        if i >= 0 then let
            var cells = ts
            val () = drop_kept_at(cells, i, kept, stamp_of(stamp), left)
        in
            cells
        end else let
            val () = stamp_drop(stamp_of(stamp))
        in
            ts
        end

implement tabs_open_kept_stamped(ts, idx, path, kept, a, left) =
    case+ answer_stamp(a) of
    | ~None_vt() => TabOpenedAsk(ts, path, TabOpenNote(NeedNote(need_path_of(path))))
    | ~Some_vt(now) =>
        case+ closed_take(kept, path, now, left) of
        | ~Some_vt(doc) => TabOpenedDone(open_doc_at(ts, idx, doc, path))
        | ~None_vt() => TabOpenedAsk(ts, path, TabOpenNote(NeedNote(need_path_of(path))))
