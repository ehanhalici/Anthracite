(* Store word i of an owned table: the table is grown to hold it first (the
   capacity is then a static index), so the store is proven. A negative index
   stores nothing and is reported. *)
fun word_store(b: &Buf >> _, i: int, v: int):<1> void = let
    val k = airlock_int(i)
in
    if k >= 0 then let
        val () = buf_index_var(b)
        val () = bufn_reserve(b, 4 * k + 4)
        val () = bufn_set32(b, k, v)
    in
        buf_unindex_var(b)
    end else
        println!("event=word_store status=rejected reason=negative_index index=", i)
end

(* clamp: 2^30 - 1 steps are never reached by a session (every edit allocates), so the count stops
   there. *)
fn counter_next(c: DocCounter):<> DocCounter = if c < SZ_MAX_VALUE then arith_add(c, 1) else c

fun hist_free_n{n:nat} .<n>. (h: HistN(n)):<1> void =
    case+ h of
    | ~HNil() => ()
    | ~HCons(b, _, rest) => let
            val () = buf_free(b)
        in
            hist_free_n(rest)
        end

fun hist_free(h: Hist):<1> void = hist_free_n(h)

(* In place: frees the last (oldest) entry; the chain never grows. *)
fun hist_drop_oldest_n{n:nat} .<n>. (h: &HistN(n) >> HistN(m)):<1> #[m:nat | m <= n] void =
    case+ h of
    | HNil() => ()
    | @HCons(_, _, rest) =>
        case+ rest of
        | HNil() => let
                prval () = fold@(h)
                val last = h
                val () = h := HNil()
            in
                hist_free_n(last)
            end
        | HCons(_, _, _) => let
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
    | HCons(_, _, rest) => hist_len_n(rest, counter_next(acc))

fn hist_len(h: !Hist):<!ntm> DocCounter = hist_len_n(h, 0)

fun hist_trim(h: Hist):<1> Hist =
    case+ ige(hist_len(h), 35) of
    | true => hist_drop_oldest(h)
    | false => h

datatype EditOp =
      OpNone
    | OpChar
    | OpBreak

fn op_code(k: EditOp):<> int =
    case+ k of
    | OpNone() => 0
    | OpChar() => 1
    | OpBreak() => 2

fun is_op(a: EditOp, b: EditOp):<1> bool = ieq(op_code(a), op_code(b))

(* The characters typed into one undo step, at most 8. *)
typedef TypingCount = [c:nat | c <= 8] int(c)

datavtype Doc_(int,int) =
    {n,t:nat} DOC(n, t) of @{
        gap = GapAt(t),
        lines = Buf,
        nodes = NodesOf(n),
        lay = Buf,
        visual = Option_vt(VisualRows),
        media = Buf,
        anchors = Buf,
        uhist = Hist,
        rhist = Hist,
        (* byte positions of the text: every step that shortens it moves them first *)
        caret = natLte(t),
        anchor = natLte(t),
        cursor_active = int,
        span = Sz,
        (* the text offset the last parse started from: it parsed [span_from, span_from + span) *)
        span_from = Sz,
        last_op = EditOp,
        typing_cnt = TypingCount,
        is_md = Toggle,
        ver = DocCounter,
        (* the version doc_compute_foldability last ran at (~1: never) *)
        fold_ver = int,
        (* Text edits since the layout of version edit_base, the last at edit_ver (~1: none):
           they changed lines [edit_first, edit_last]; edit_whole when one of them changed the
           line count, the node count or the folded lines (edit_damage.hats). *)
        edit_base = int,
        edit_ver = int,
        edit_first = DocLine,
        edit_last = DocLine,
        edit_whole = bool,
        (* the visual rows were current at the last layout of the current version, so its node
           heights were stamped from the line table *)
        edit_visual = bool,
        folds = Buf,
        flash_line = int,
        flash_start = int,
        flash_end = int,
        flash_time = Deadline,
        embed_level = int,
        pending_jump = int,
        (* a keyboard caret motion or text edit asks the next drawn frame to bring the caret
           row into view (doc_request_follow) *)
        follow_caret = bool,
        view_start = int,
        view_finish = int,
        parse_generation = DocCounter,
        parse_status = int,
        regions = Buf,
        hidden = Buf
        (* the note on disk (doc_disk.hats) *)
        ,
        adopted = bool,
        unsaved_at = Instant,
        conflict = DocConflict,
        base = Buf
    }

(* The gap buffer's logical length is its capacity: every byte of the allocation is
   addressable, so every byte can be read through GapOf (doc_byte_at, doc_peek). The line
   table's logical length is four bytes per line start and the node table's is
   NODE_BYTES per node, so the counts nlines and nnodes are those lengths and no
   second field can disagree with the table. *)
fun lines_buf_make():<1> Buf = let
    var b = buf_make(64 * 4)
    val () = buf_extend(b, 4)
in
    b
end

(* skill.md 1. kural istisnasi: ATS2 soyut tip gerceklemesi (sats'taki absviewtype). Kanit disi cast veya ham C yoktur. *)
assume DocOf(n:int,t:int) = Doc_(n, t)

#include "data_ast/document/private/doc/doc_visual_owner.hats"
#include "data_ast/document/private/doc/doc_visual_index_impl.hats"

implement doc_open() =
    DOC(@{
        gap = gap_make(255),
        lines = lines_buf_make(),
        nodes = nodes_make(),
        lay = layout_open(),
        visual = None_vt(),
        media = buf_make(0),
        anchors = buf_make(0),
        uhist = HNil(),
        rhist = HNil(),
        caret = 0,
        anchor = 0,
        cursor_active = 0,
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
        folds = buf_make(64 * 4),
        flash_line = ~1,
        flash_start = 0,
        flash_end = 0,
        flash_time = 0LL,
        embed_level = 0,
        pending_jump = ~1,
        follow_caret = false,
        view_start = 0,
        view_finish = ~1,
        parse_generation = 0,
        parse_status = 0,
        regions = buf_make(64 * 16),
        hidden = buf_make(DOC_OPEN_HIDDEN_INITIAL_BYTES),
        adopted = false,
        unsaved_at = 0LL,
        conflict = DocInSync,
        base = buf_make(0)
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
            val ok = ige(s.flash_line, 0) andalso now < s.flash_time
            val res = (
                if ok then
                    stored_ref("flash_line", s.flash_line)
                else
                    ~1
            )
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
            val level = stored_nat("embed_level", s.embed_level)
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
            val v = ine(s.cursor_active, 0)
        in
            fold@(d);
            v
        end

implement doc_set_cursor_active(d, active) =
    case+ d of
    | @DOC(s) => let
            val () = s.cursor_active := (if active then 1 else 0)
        in
            fold@(d)
        end

implement doc_free(d) = let
    val+ ~DOC(s) = d
    val () = visual_release(s.visual)
    val () = buf_free(s.media)
    val () = buf_free(s.anchors)
    val () = gap_free(s.gap)
    val () = buf_free(s.lines)
    val () = layout_dispose(s.lay)
    val () = nodes_free(s.nodes)
    val () = buf_free(s.folds)
    val () = buf_free(s.regions)
    val () = buf_free(s.hidden)
    val () = buf_free(s.base)
    val () = hist_free(s.uhist)
in
    hist_free(s.rhist)
end

fn d_ver{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<> [v:nat] int(v) =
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
            val current = ieq(s.fold_ver, s.ver)
        in
            fold@(d);
            current
        end

implement fold_count(d) =
    case+ d of
    | @DOC(s) => let
            val () = buf_index_var(s.folds)
            val [l:int] l = bufn_len(s.folds)
            val () = buf_unindex_var(s.folds)
        in
            fold@(d);
            l / 4
        end

(* The fold table: one word per folded offset, the count is the logical length
   divided by 4. Every walk runs over the table opened as a BufN: the logical
   length m is at most the capacity (an index fact of bufn_len), a word i is
   read or written only under 4*i + 4 <= m, and the metric is the bytes left
   (m - 4*i), so no index is checked and nothing can fail. *)
fun folds_has_at{c,m,i:nat | m <= c; 4 * i <= m} .<m-4*i>. (
    b: !BufN(c),
    m: int(m),
    i: int(i),
    off: int
):<1> bool =
    if 4 * i + 4 <= m then (
        if ieq(bufn_get32(b, i), off) then
            true
        else
            folds_has_at(b, m, i + 1, off)
    ) else
        false

(* The index of the first word equal to off, or ~1. *)
fun folds_find_at{c,m,i:nat | m <= c; 4 * i <= m} .<m-4*i>. (
    b: !BufN(c),
    m: int(m),
    i: int(i),
    off: int
):<1> [r:int | r >= ~1; r < 0 || 4 * r + 4 <= m] int(r) =
    if 4 * i + 4 <= m then (
        if ieq(bufn_get32(b, i), off) then
            i
        else
            folds_find_at(b, m, i + 1, off)
    ) else
        ~1

(* Close the gap left by word j: every later word moves down by one. *)
fun folds_shift_down{c,m,j:nat | m <= c; 4 * j + 4 <= m} .<m-4*j>. (
    b: !BufN(c),
    m: int(m),
    j: int(j)
):<!wrt> void =
    if 4 * j + 8 <= m then let
        val () = bufn_set32(b, j, bufn_get32(b, j + 1))
    in
        folds_shift_down(b, m, j + 1)
    end else
        ()

fun folds_del_open{c:nat}(b: !BufN(c), off: int):<1> void = let
    val m = bufn_len(b)
    val r = folds_find_at(b, m, 0, off)
in
    if r >= 0 then let
        val () = folds_shift_down(b, m, r)
    in
        bufn_set_len(b, m - 4)
    end else
        ()
end

(* Every word at or after `at` moves by delta. *)
fun folds_shift_at{c,m,i:nat | m <= c; 4 * i <= m} .<m-4*i>. (
    b: !BufN(c),
    m: int(m),
    i: int(i),
    at: Sz,
    delta: DocDelta
):<1> void =
    if 4 * i + 4 <= m then let
        val () = let
            (* A word below 0 lies before every edit (at is never below 0): it stays. *)
            val raw = bufn_get32(b, i)
        in
            if raw >= 0 then let
                val v = stored_size("fold_offset", raw)
            in
                if v >= at then
                    bufn_set32(b, i, arith_add(v, delta))
                else
                    ()
            end else
                ()
        end
    in
        folds_shift_at(b, m, i + 1, at, delta)
    end else
        ()

(* The size a stored fold word holds; a word below 0 holds none (it is kept as it is). *)
fun fold_offset_of(raw: I32):<1> Sz =
    if raw >= 0 then
        stored_size("fold_offset", raw)
    else
        0

(* One pass over the words with a read cursor r and a write cursor w <= r: words
   before the edit stay, words inside the deleted span [at, at + del) are
   dropped, later words move by ins - del. The result is the number of words kept. *)
fun folds_edit_at{c,m,r,w:nat | m <= c; 4 * r <= m; w <= r} .<m-4*r>. (
    b: !BufN(c),
    m: int(m),
    r: int(r),
    w: int(w),
    at: Sz,
    del: Sz,
    ins: Sz
):<1> [k:nat | 4 * k <= m] int(k) =
    if 4 * r + 4 <= m then let
        (* A word below 0 lies before every edit (at is never below 0): it is kept as it is. *)
        val raw = bufn_get32(b, r)
        val off = fold_offset_of(raw)
    in
        if raw >= 0 andalso off >= at andalso off < arith_add(at, del) then
            folds_edit_at(b, m, r + 1, w, at, del, ins)
        else let
            val () =
                if raw < 0 then
                    bufn_set32(b, w, raw)
                else if off < at then
                    bufn_set32(b, w, off)
                else
                    bufn_set32(b, w, arith_add(off, arith_sub(ins, del)))
        in
            folds_edit_at(b, m, r + 1, w + 1, at, del, ins)
        end
    end else
        w
