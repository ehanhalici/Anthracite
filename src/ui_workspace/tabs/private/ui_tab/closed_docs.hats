(* Closed-tab document cache (see ClosedDocs in ui_tab.sats). Pure ATS2: the file stamps
   it compares are answers to NeedStamp requests (effect/need.sats). *)
macdef CLOSED_DOCS_MAX_ENTRIES = 32
macdef CLOSED_DOCS_BUDGET_BYTES = 268435456
(* The walks over the kept list take one step more than the entry limit, so the limit itself is reached. *)
macdef CLOSED_DOCS_WALK_FUEL = 33
(* Rough resident size of a kept document: text plus rows, analyses, layout. *)
macdef CLOSED_DOC_BYTES_PER_TEXT_BYTE = 16
macdef CLOSED_DOC_TEXT_LIMIT_BYTES = 16777216

fun same_stamp(a: FileStamp, b: FileStamp): bool = file_stamp_same(a, b)

(* A store made with closed_docs_make(false) keeps nothing (the shell read
   ANTHRACITE_TAB_CACHE=0 once, when the application opened). *)
implement closed_docs_make(keep) = if keep then ClosedNone() else ClosedOff()

fun closed_off(kept: !ClosedDocs): bool =
    case+ kept of
    | ClosedOff() => true
    | ClosedNone() => false
    | ClosedKept(_, _, _, _, _) => false

implement closed_docs_on(kept) = not(closed_off(kept))

fun closed_docs_free_walk{n:nat} .<n>. (kept: ClosedDocList(n)): void =
    case+ kept of
    | ~ClosedNone() => ()
    | ~ClosedOff() => ()
    | ~ClosedKept(path, stamp, bytes, doc, rest) => let
            val () = buf_free(path)
            val () = doc_free(doc)
        in
            closed_docs_free_walk(rest)
        end

implement closed_docs_free(kept) = closed_docs_free_walk(kept)

fun closed_count{n,a:nat} .<n>. (left: int(n), kept: !ClosedDocs, acc: int(a)): [c:nat] int(c) =
    if left = 0 then
        acc
    else
        case+ kept of
        | ClosedNone() => acc
        | ClosedOff() => acc
        | ClosedKept(path, stamp, bytes, doc, rest) => closed_count(left - 1, rest, acc + 1)

implement closed_docs_count(kept) = closed_count(CLOSED_DOCS_WALK_FUEL, kept, 0)

fun closed_drop_all(kept: ClosedDocs): ClosedDocs = let
    val () = closed_docs_free(kept)
in
    ClosedNone()
end

(* Keeps the first entries while both limits hold; frees the rest (in place). *)
fun closed_trim_at{n:nat} .<n>. (
    left: int(n),
    kept: &ClosedDocs >> _,
    count: int,
    used: int,
    max_count: int,
    max_bytes: int
): void =
    if left = 0 then
        kept := closed_drop_all(kept)
    else
        case+ kept of
        | ClosedNone() => ()
        | ClosedOff() => ()
        | @ClosedKept(path, stamp, bytes, doc, rest) =>
            if ige(count, max_count) orelse igt(iadd(used, bytes), max_bytes) then let
                prval () = fold@(kept)
            in
                kept := closed_drop_all(kept)
            end else let
                val () = closed_trim_at(
                    left - 1,
                    rest,
                    iadd(count, 1),
                    iadd(used, bytes),
                    max_count,
                    max_bytes
                )
                prval () = fold@(kept)
            in
                ()
            end

(* Removes the entry for `path`; returns its document when the file is unchanged. *)
fun closed_take{n:nat} .<n>. (
    left: int(n),
    kept: &ClosedDocs >> _,
    path: !Buf,
    now: FileStamp
): Option_vt(Doc) =
    if left = 0 then
        None_vt()
    else
        case+ kept of
        | ClosedNone() => None_vt()
        | ClosedOff() => None_vt()
        | @ClosedKept(p, stamp, bytes, doc, rest) =>
            if buffer_equal_from(p, path, 0) then let
                val same = same_stamp(stamp, now)
                prval () = fold@(kept)
            in
                case+ kept of
                | ~ClosedKept(p2, _, _, found, tail) => let
                        val () = buf_free(p2)
                        val () = kept := tail
                    in
                        if same then
                            Some_vt(found)
                        else let
                            val () = doc_free(found)
                        in
                            None_vt()
                        end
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
                val result = closed_take(left - 1, rest, path, now)
                prval () = fold@(kept)
            in
                result
            end

fun closed_keep(doc: Doc, path: !Buf, kept: &ClosedDocs >> _, stamp: Option_vt(FileStamp)): void =
    case+ stamp of
    | ~None_vt() => doc_free(doc)
    | ~Some_vt(stamp) => let
            val bytes = imul(
                imin(doc_text_len(doc), CLOSED_DOC_TEXT_LIMIT_BYTES),
                CLOSED_DOC_BYTES_PER_TEXT_BYTE
            )
            val stale = closed_take(CLOSED_DOCS_WALK_FUEL, kept, path, stamp)
            val () =
                case+ stale of
                | ~None_vt() => ()
                | ~Some_vt(old) => doc_free(old)
            val () = kept := ClosedKept(buffer_clone(path), stamp, bytes, doc, kept)
        in
            closed_trim_at(
                CLOSED_DOCS_WALK_FUEL,
                kept,
                0,
                0,
                CLOSED_DOCS_MAX_ENTRIES,
                CLOSED_DOCS_BUDGET_BYTES
            )
        end

implement closed_docs_trim(kept, count, bytes) =
    closed_trim_at(CLOSED_DOCS_WALK_FUEL, kept, 0, 0, count, bytes)

fun stamp_of(a: Option_vt(Answer(nk_stamp))): Option_vt(FileStamp) =
    case+ a of
    | ~None_vt() => None_vt()
    | ~Some_vt(x) => answer_stamp(x)

fun stamp_drop(s: Option_vt(FileStamp)): void =
    case+ s of
      ~None_vt() => ()
    | ~Some_vt(_) => ()

(* Tab closing as in tabs_drop_saved: a failed save keeps the tab. The stamp of the saved
   file (asked by tabs_keep_plan) names the kept document. *)
fun drop_head_kept(
    doc: Doc,
    path: Buf,
    title: Buf,
    sc: int,
    rest: Tabs,
    kept: &ClosedDocs >> _,
    stamp: Option_vt(FileStamp)
): Tabs = let
    val () = closed_keep(doc, path, kept, stamp)
    val () = buf_free(path)
    val () = buf_free(title)
    val () = seen_int(sc) (* the scroll offset of a closed tab is not kept with its document *)
in
    rest
end

fun drop_kept_at{n:nat} .<n>. (
    ts: &TabList(n) >> [m:nat] TabList(m),
    i: int,
    kept: &ClosedDocs >> _,
    stamp: Option_vt(FileStamp)
): void =
    case+ ts of
    | TNil() => stamp_drop(stamp)
    | @TCons(_, _, _, _, rest) =>
        if ieq(i, 0) then let
            prval () = fold@(ts)
        in
            case+ ts of
            | ~TCons(doc, path, title, sc, tail) =>
                ts := drop_head_kept(doc, path, title, sc, tail, kept, stamp)
            | ~TNil() => let
                    val () = ts := TNil()
                in
                    stamp_drop(stamp)
                end
        end else let
            val () = drop_kept_at(rest, isub(i, 1), kept, stamp)
            prval () = fold@(ts)
        in
            ()
        end

fun keep_path_at{n:nat} .<n>. (ts: !TabList(n), i: int): Option_vt(Need(nk_stamp)) =
    case+ ts of
    | TNil() => None_vt()
    | TCons(_, path, _, _, rest) =>
        if ieq(i, 0) then
            Some_vt(NeedStamp(need_path_of(path)))
        else
            keep_path_at(rest, isub(i, 1))

implement tabs_keep_plan(ts, i, saved, image, kept) = let
    val off = closed_off(kept)
in
    if not(saved) orelse image orelse off then
        None_vt()
    else
        keep_path_at(ts, i)
end

implement tabs_drop_kept_saved(ts, i, saved, kept, stamp) =
    if not(saved) then let
        val () =
            case+ stamp of
              ~None_vt() => ()
            | ~Some_vt(a) => answer_free(a)
    in
        ts
    end else let
        var cells = ts
        val () = drop_kept_at(cells, i, kept, stamp_of(stamp))
    in
        cells
    end

implement tabs_open_kept_stamped(ts, path, kept, a) =
    case+ answer_stamp(a) of
    | ~None_vt() => TabOpenedAsk(ts, path, TabOpenNote(NeedNote(need_path_of(path))))
    | ~Some_vt(now) => (
            case+ closed_take(CLOSED_DOCS_WALK_FUEL, kept, path, now) of
            | ~Some_vt(doc) => TabOpenedDone(open_loaded(ts, doc, path))
            | ~None_vt() => TabOpenedAsk(ts, path, TabOpenNote(NeedNote(need_path_of(path))))
        )
