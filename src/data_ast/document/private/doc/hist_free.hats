(* clamp: 2^30 - 1 steps are never reached by a session (every edit allocates), so the count stops
   there. *)
fn counter_next(c: DocCounter):<> DocCounter = if c < SZ_MAX_VALUE then arith_add(c, 1) else c

fun hist_free_n{n:nat} .<n>. (h: HistN(n)):<1> void =
    case+ h of
    | ~HNil() => ()
    | ~HCons(b, _, kept, rest) => let
            val () = buf_free(b)
            val () = fold_column_free(kept)
        in
            hist_free_n(rest)
        end

fun hist_free(h: Hist):<1> void = hist_free_n(h)

(* In place: frees the last (oldest) entry; the chain never grows. *)
fun hist_drop_oldest_n{n:nat} .<n>. (h: &HistN(n) >> HistN(m)):<1> #[m:nat | m <= n] void =
    case+ h of
    | HNil() => ()
    | @HCons(_, _, _, rest) =>
        case+ rest of
        | HNil() => let
                prval () = fold@(h)
                val last = h
                val () = h := HNil()
            in
                hist_free_n(last)
            end
        | HCons(_, _, _, _) => let
                val () = hist_drop_oldest_n(rest)
                prval () = fold@(h)
            in
                ()
            end

fun hist_drop_oldest(h: Hist):<1> Hist = let
    var cells = h
    val () = hist_drop_oldest_n(cells)
in
    cells
end

fun hist_len_n{n:nat} .<n>. (h: !HistN(n), acc: DocCounter):<!ntm> DocCounter =
    case+ h of
    | HNil() => acc
    | HCons(_, _, _, rest) => hist_len_n(rest, counter_next(acc))

fn hist_len(h: !Hist):<!ntm> DocCounter = hist_len_n(h, 0)

fun hist_trim(h: Hist):<1> Hist =
    case+ (hist_len(h) >= 35) of
    | true => hist_drop_oldest(h)
    | false => h

datatype EditOp =
      OpNone
    | OpChar
    | OpBreak

fn op_code(k: EditOp):<> [c:nat | c <= 2] int(c) =
    case+ k of
    | OpNone() => 0
    | OpChar() => 1
    | OpBreak() => 2

fun is_op(a: EditOp, b: EditOp):<1> bool = op_code(a) = op_code(b)

(* A version of the document (~1: none). *)
typedef VersionMark = [v:int | ~1 <= v; v <= SZ_MAX] int(v)

(* A line asked for (~1: none). *)
typedef LineMark = [l:int | ~1 <= l] int(l)

(* The characters typed into one undo step, at most 8. *)
typedef TypingCount = [c:nat | c <= 8] int(c)

(* The media nodes of a table of n nodes, each below n: a table of another count is another type, so
   an index cannot outlive the table it was built from. *)
datavtype MediaIndex(int) =
    | {n:nat} MediaStale(n)
    | {n:nat} MediaNone(n)
    | {n:nat}{k:nat | k <= n; k <= DOC_NODE_MAX}{l:addr} MediaBuilt(n) of (
          arrayptr(NodeIx(n), l, k),
          int(k)
      )

fun media_index_free{n:nat}(index: MediaIndex(n)):<1> void =
    case+ index of
    | ~MediaStale() => ()
    | ~MediaNone() => ()
    | ~MediaBuilt(nodes, k) => mem_array_free<NodeIx(n)>(nodes, i2sz(k))

datavtype Doc_(int,int) =
    {n,t:nat} DOC(n, t) of @{
        gap = GapAt(t),
        lines = LineTable,
        nodes = NodesOf(n),
        lay = Layout,
        visual = Option_vt(VisualRows),
        media = MediaIndex(n),
        anchors = AnchorIndex,
        uhist = Hist,
        rhist = Hist,
        (* byte positions of the text: every step that shortens it moves them first *)
        caret = natLte(t),
        anchor = natLte(t),
        cursor_active = Toggle,
        span = Sz,
        (* the text offset the last parse started from: it parsed [span_from, span_from + span) *)
        span_from = Sz,
        last_op = EditOp,
        typing_cnt = TypingCount,
        is_md = Toggle,
        ver = DocCounter,
        (* the version doc_compute_foldability last ran at (~1: never) *)
        fold_ver = VersionMark,
        (* Text edits since the layout of version edit_base, the last at edit_ver (~1: none):
           they changed lines [edit_first, edit_last]; edit_whole when one of them changed the
           line count, the node count or the folded lines (edit_damage.hats). *)
        edit_base = [e:int | e >= ~1; e < SZ_MAX] int(e),
        edit_ver = VersionMark,
        edit_first = DocLine,
        edit_last = DocLine,
        edit_whole = bool,
        (* the visual rows were current at the last layout of the current version, so its node
           heights were stamped from the line table *)
        edit_visual = bool,
        folds = FoldColumn(t),
        flash_line = LineMark,
        flash_start = Nat,
        flash_end = Nat,
        flash_time = Deadline,
        embed_level = Nat,
        pending_jump = LineMark,
        (* the line a restored view starts at (doc_request_place) *)
        pending_place = [l:int | ~1 <= l; l < DOC_LINE_MAX] int(l),
        (* a keyboard caret motion or text edit asks the next drawn frame to bring the caret
           row into view (doc_request_follow) *)
        follow_caret = bool,
        view_start = DocPos,
        (* ~1: to the end of the text *)
        view_finish = [e:int | ~1 <= e; e <= DOC_TEXT_MAX] int(e),
        parse_generation = DocCounter,
        parse_status = ParseStatus,
        regions = FoldTable,
        hidden = Buf,
        (* the work done on the document and its reports, newest first, until they are taken *)
        tally = WorkTally,
        reports = WorkReports
        (* the note on disk (doc_disk.hats) *)
        ,
        adopted = bool,
        unsaved_at = Instant,
        conflict = DocConflict,
        base = Buf,
        (* the changes of a write of this program the watcher has not told of (doc_own_write_hold) *)
        own_changes = OwnChanges,
        (* meaningful while own_changes is above 0 *)
        own_stamp = FileStamp
    }

(* The gap buffer's logical length is its capacity: every byte of the allocation is
   addressable, so every byte can be read through GapOf (doc_byte_at, doc_peek). *)

(* skill.md 1. kural istisnasi: ATS2 soyut tip gerceklemesi (sats'taki absviewtype). Kanit disi cast veya ham C yoktur. *)
assume DocOf(n,t) = Doc_(n, t)

#include "data_ast/document/private/doc/doc_work.hats"
#include "data_ast/document/private/doc/doc_visual_owner.hats"
#include "data_ast/document/private/doc/doc_visual_index_impl.hats"

implement doc_open() =
    DOC(@{
        gap = gap_make(255),
        lines = lines_make(),
        nodes = nodes_make(NODES_ROOM_INITIAL),
        lay = layout_open(),
        visual = None_vt(),
        media = MediaStale(),
        anchors = AnchorsUnbuilt(),
        uhist = HNil(),
        rhist = HNil(),
        caret = 0,
        anchor = 0,
        cursor_active = Off,
        span = 0,
        span_from = 0,
        last_op = OpNone,
        typing_cnt = 0,
        is_md = On,
        ver = 0,
        fold_ver = ~1,
        edit_base = ~1,
        edit_ver = ~1,
        edit_first = 0,
        edit_last = 0,
        edit_whole = false,
        edit_visual = false,
        folds = FoldsNone(),
        flash_line = ~1,
        flash_start = 0,
        flash_end = 0,
        flash_time = 0LL,
        embed_level = 0,
        pending_jump = ~1,
        pending_place = ~1,
        follow_caret = false,
        view_start = 0,
        view_finish = ~1,
        parse_generation = 0,
        parse_status = ParseOk,
        regions = fold_table_make(DOC_REGIONS_INITIAL),
        hidden = buf_make(DOC_OPEN_HIDDEN_INITIAL_BYTES),
        tally = work_tally_zero(),
        reports = WorkReportsNil(),
        adopted = false,
        unsaved_at = 0LL,
        conflict = DocInSync,
        base = buf_make(0),
        own_changes = 0,
        own_stamp = @{seconds = 0LL, nanoseconds = 0, length = 0LL, device = 0ULL, inode = 0ULL}
    })

implement doc_set_flash_span(d, line, start, finish, until) =
    case+ d of
    | @DOC(s) => let
            val () = s.flash_line := line
            val () = s.flash_start := start
            val () = s.flash_end := finish
            val () = s.flash_time := until
        in
            fold@(d)
        end

implement doc_set_flash(d, line, until) = doc_set_flash_span(d, line, 0, 0, until)

implement doc_get_flash_span(d, now, out_st, out_en) =
    case+ d of
    | @DOC(s) => let
            val ok = s.flash_line >= 0 andalso now < s.flash_time
            val res = (if ok then s.flash_line else ~1): LineMark
            val () = out_st := (if ok then s.flash_start else 0)
            val () = out_en := (if ok then s.flash_end else 0)
        in
            fold@(d);
            res
        end

implement doc_is_md(d) =
    case+ d of
    | @DOC(s) => let
            val v = s.is_md
        in
            fold@(d);
            v
        end

implement doc_set_md(d, v) =
    case+ d of
    | @DOC(s) => let
            val () = s.is_md := v
        in
            fold@(d)
        end

implement doc_embed_level(d) =
    case+ d of
    | @DOC(s) => let
            val level = s.embed_level
        in
            fold@(d);
            level
        end

implement doc_set_embed_level(d, level) =
    case+ d of
    | @DOC(s) => let
            val () = s.embed_level := level
        in
            fold@(d)
        end

implement doc_cursor_active(d) =
    case+ d of
    | @DOC(s) => let
            val v = is_on(s.cursor_active)
        in
            fold@(d);
            v
        end

implement doc_set_cursor_active(d, active) =
    case+ d of
    | @DOC(s) => let
            val () = s.cursor_active := active
        in
            fold@(d)
        end

implement doc_free(d) = let
    val+ ~DOC(s) = d
    val () = visual_release(s.visual)
    val () = media_index_free(s.media)
    val () = anchor_index_free(s.anchors)
    val () = gap_free(s.gap)
    val () = lines_free(s.lines)
    val () = layout_dispose(s.lay)
    val () = nodes_free(s.nodes)
    val () = fold_column_free(s.folds)
    val () = fold_table_free(s.regions)
    val () = buf_free(s.hidden)
    val () = buf_free(s.base)
    val () = hist_free(s.uhist)
    val () = hist_free(s.rhist)
in
    @{tally = s.tally, reports = s.reports}
end

fn d_ver{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<> DocCounter =
    case+ d of
    | @DOC(s) => let
            val v = s.ver
        in
            fold@(d);
            v
        end

fun d_bump_ver{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm,!wrt> void =
    case+ d of
    | @DOC(s) => let
            val () = s.ver := counter_next(s.ver)
        in
            fold@(d)
        end

implement doc_bump_ver(d) = d_bump_ver(d)

(* Foldability is stamped with the version it was computed at: every edit, fold toggle and
   load recomputes it right after its version bump, so a layout of the same version reuses it. *)
fun d_fold_stamp{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm,!wrt> void =
    case+ d of
    | @DOC(s) => let
            val () = s.fold_ver := s.ver
        in
            fold@(d)
        end

fun d_fold_current{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> bool =
    case+ d of
    | @DOC(s) => let
            val current = s.fold_ver = s.ver
        in
            fold@(d);
            current
        end

implement fold_count(d) =
    case+ d of
    | @DOC(s) => let
            val n = fold_column_count(s.folds)
        in
            fold@(d);
            n
        end
