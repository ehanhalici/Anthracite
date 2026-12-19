(* Var olan bir dosya yuklenemezse bos belge kaydetmeye yol acmamak icin
   hata raporlanir ve false doner. Dosya yoksa (yeni belge) true doner. *)
implement doc_load_read_checked(d, path, r) = let
    val present = (
        case+ r of
        | NoteRead(_) => true
        | NoteMissing() => false
        | NoteRejected(_) => true
    ): bool
    val res = doc_load_read(d, path, r)
in
    if res then
        true
    else if present then let
        val () = report_failure("doc_load", path)
    in
        false
    end else
        true
end

(* Climbs parent links; a parent always precedes its child in node order
   (doc_node_add rejects a later parent), so the index i falls each step. *)
fun find_task_node_up{n,t:nat}{i:nat | i < n} .<i>. (
    d: !DocOf(n, t),
    i: int(i)
):<1> [r:int | r >= ~1; r < n] int(r) =
    if is_kind(doc_node_kind_at(d, i), KTask) then
        i
    else let
        val [p:int] p = airlock_int(doc_node_parent_at(d, i))
    in
        if p < 0 then
            ~1
        else if p < i then
            find_task_node_up(d, p)
        else
            ~1
    end

fun toggle_fold_at{nD1,tD1:nat}(d: !DocOf(nD1, tD1), off: int):<1> void = let
    val () =
        if fold_has(d, off) then
            fold_del(d, off)
        else
            fold_add(d, off)
    val () = d_bump_ver(d)
in
    doc_compute_foldability(d)
end

implement doc_toggle(d, i0) = let
    val n = doc_node_count(d)
in
    case+ node_ix(n, i0) of
    | @{found = false, at = _} => ()
    | @{found = true, at = k} => let
            val st = doc_node_start_at(d, k)
            val line = doc_line_of(d, st)
            val reg = doc_line_region(d, line)
        in
            if reg < 0 then
                ()
            else
                case+ doc_region_row(d, reg) of
                | ~Some_vt(row) => toggle_fold_at(d, row.offset)
                | ~None_vt() => ()
        end
end

fun deep_toggle_one{nD1,tD1:nat}{r,nreg:int | r <= nreg; nreg <= SZ_MAX} .<nreg-r>. (
    d: !DocOf(nD1, tD1),
    r: int(r),
    nreg: int(nreg),
    owner_l: int,
    fend_l: int,
    target_coll: int
):<1> void =
    if r >= nreg then
        ()
    else
        case+ doc_region_row(d, r) of
        | ~Some_vt(row) => let
                val o = row.owner
                val () =
                    if ige(o, owner_l) andalso ilt(o, fend_l) then (
                        if ieq(target_coll, 1) then
                            fold_add(d, row.offset)
                        else
                            fold_del(d, row.offset)
                    ) else
                        ()
            in
                deep_toggle_one(d, r + 1, nreg, owner_l, fend_l, target_coll)
            end
        | ~None_vt() => ()

fun toggle_region_subtree{nD1,tD1:nat}(d: !DocOf(nD1, tD1), reg: int):<1> void =
    if reg < 0 then
        ()
    else
        case+ doc_region_row(d, reg) of
        | ~Some_vt(row) => let
                val target_coll = (if fold_has(d, row.offset) then 0 else 1): int
                val nreg = doc_region_count(d)
                val () = deep_toggle_one(d, 0, nreg, row.owner, row.fend, target_coll)
                val () = d_bump_ver(d)
            in
                doc_compute_foldability(d)
            end
        | ~None_vt() => ()

implement doc_toggle_deep(d, i0) = let
    val n = doc_node_count(d)
in
    case+ node_ix(n, i0) of
    | @{found = false, at = _} => ()
    | @{found = true, at = k} =>
        toggle_region_subtree(d, doc_line_region(d, doc_line_of(d, doc_node_start_at(d, k))))
end

(* The box "[x]" in [p, en): both brackets are bytes below the text length t, so p + 2 < t is the
   walk's condition and t - p its measure. *)
fun task_box_find_in{n,t:nat}{p:nat | p + 2 < t} .<t-p>. (
    d: !DocOf(n, t),
    tl: int(t),
    en: int,
    p: int(p)
):<1> [r:int | r >= ~1] int(r) = let
    prval () = doc_bounds(d)
in
    if ige(p, en) then
        ~1
    else if ieq(doc_byte_at(d, p), CHAR_LBRACKET)
        andalso ieq(doc_byte_at(d, arith_add(p, 2)), CHAR_RBRACKET)
    then
        arith_add(p, 1)
    else if arith_add(p, 3) >= tl then
        ~1
    else
        task_box_find_in(d, tl, en, arith_add(p, 1))
end

(* The position of a task box: a byte of the text, so below its size limit. *)
typedef BoxPos = [p:nat | p < DOC_TEXT_MAX] int(p)

(* A start outside the text has no box. *)
fun task_box_find{n,t:nat}(d: !DocOf(n, t), en: int, st: int):<1> [r:int | r >= ~1] int(r) = let
    prval () = doc_bounds(d)
    val tl = doc_text_len(d)
in
    case+ text_ix(tl, st) of
    | @{found = false, at = _} => ~1
    | @{found = true, at = p} =>
        if arith_add(p, 2) >= tl then
            ~1
        else
            task_box_find_in(d, tl, en, p)
end

fun task_next_state(cur: int):<1> int = task_mark_byte(task_next_mark(task_mark_of(cur)))

fun replace_task_mark(d: &Doc >> Doc, pos: BoxPos, nxt: int):<1> void = let
    var nb = buf_make(REPLACE_TASK_MARK_BUFFER_INITIAL_BYTES)
    val () = buf_push(nb, nxt)
    val () = doc_set_caret_move(d, pos)
    val () = doc_set_caret_extend(d, arith_add(pos, 1))
    val () = doc_delete(d)
    val () = doc_insert_buf(d, nb, 1)
in
    buf_free(nb)
end

(* The task box position and the byte in it; none when the node is not a task or has no box. *)
fun task_box_target{n,t:nat}(d: !DocOf(n, t), i0: int):<1> Option_vt(@(BoxPos, int)) = let
    prval () = doc_bounds(d)
    val n = doc_node_count(d)
in
    case+ node_ix(n, i0) of
    | @{found = false, at = _} => None_vt()
    | @{found = true, at = k0} =>
        case+ node_ix(n, find_task_node_up(d, k0)) of
        | @{found = false, at = _} => None_vt()
        | @{found = true, at = k} =>
            if not(is_kind(doc_node_kind_at(d, k), KTask)) then
                None_vt()
            else let
                val st = doc_node_start_at(d, k)
                val pos = task_box_find(d, doc_node_end_at(d, k), st)
            in
                case+ text_ix(doc_text_len(d), pos) of
                | @{found = false, at = _} => None_vt()
                | @{found = true, at = q} => Some_vt(@(q, doc_byte_at(d, q)))
            end
end

implement doc_toggle_task(d, i0) =
    case+ task_box_target(d, i0) of
    | ~None_vt() => ()
    | ~Some_vt(pc) => let
            val @(pos, cur) = pc
        in
            replace_task_mark(d, pos, task_next_state(cur))
        end

implement column_w(avail) =
    if avail < 720 then
        avail
    else if avail > 850 then
        850
    else
        avail

implement column_x(pane, avail) = arith_add(pane, px_half(arith_sub(avail, column_w(avail))))

implement readable_col_w(avail, lh) =
    if avail < 720 then
        avail
    else if lh <= 26 then
        min(850, avail)
    else let
        val target = max(850, arith_mul(lh, 32))
        val max_fit = max(min(850, avail), arith_sub(avail, 64))
    in
        min(target, max_fit)
    end

implement readable_col_x(pane, avail, lh) =
    arith_add(pane, px_half(arith_sub(avail, readable_col_w(avail, lh))))

fun has_kind_left{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    nn: int(n),
    k: NodeKind,
    i: int(i)
):<1> int =
    if i >= nn then
        0
    else let
        val ki = doc_node_kind_at(d, i)
        val kc = kind_code(k)
        val kic = kind_code(ki)
        val hit = (
            if ieq(kc, kic) then
                true
            else if ieq(kc, kind_code(KImage)) andalso ieq(kic, kind_code(KEmbed)) then
                true
            else
                false
        )
    in
        if hit then 1 else has_kind_left(d, nn, k, i + 1)
    end

fun has_kind{n,t:nat}(d: !DocOf(n, t), k: NodeKind, i0: int):<1> int = let
    val nn = doc_node_count(d)
    val [i:int] i = airlock_int(i0)
in
    if i < 0 then
        0
    else if i <= nn then
        has_kind_left(d, nn, k, i)
    else
        0
end

fun put_str(d: &Doc >> Doc, s: string):<1> void = let
    val n = strlen_of(s)
in
    if strlen_fits(n) then
        doc_insert(d, c_str_ptr(s), n)
    else
        ()
end

(* k paragraphs: the paragraphs left are the measure. *)
fun fill_paras{k:nat} .<k>. (d: &Doc >> Doc, k: int(k)):<1> void =
    if k > 0 then let
        val () = put_str(d, "paragraf\n\n")
    in
        fill_paras(d, arith_sub(k, 1))
    end else
        ()

fun first_heading_left{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    nn: int(n),
    i: int(i)
):<1> [r:int | r >= ~1; r < n] int(r) =
    if i >= nn then
        ~1
    else if is_kind(doc_node_kind_at(d, i), KH1) then
        i
    else
        first_heading_left(d, nn, i + 1)

fun first_heading{n,t:nat}(d: !DocOf(n, t), i0: int):<1> [r:int | r >= ~1; r < n] int(r) = let
    val nn = doc_node_count(d)
    val [i:int] i = airlock_int(i0)
in
    if i < 0 then
        ~1
    else if i <= nn then
        first_heading_left(d, nn, i)
    else
        ~1
end

fun selftest_gap_check(d: &Doc >> Doc):<1> int = let
    val () = put_str(d, "ab")
    val () = doc_caret_step(d, move_by(StepLeft))
    val () = doc_backspace(d)
in
    (
        if ieq(doc_text_len(d), 1) andalso byte_is(d, 0, 98) andalso ieq(doc_caret(d), 0) then
            1
        else
            0
    )
end

fun selftest_fill_markdown(d: &Doc >> Doc):<1> void = let
    val () = doc_caret_step(d, move_by(StepRight))
    val () = put_str(
        d,
        "\n# Baslik\n\n- madde\n- [ ] gorev\n- [x] bitti\n\n> alinti\n\n```\nkod\n```\n\n| a | b |\n| --- | --- |\n| 1 | 2 |\n\n[[Sayfa|ad]] ![[Resim.png]] #etiket/alt ==vurgu== $x$ $$y$$\n\n[^1]: not\n"
    )
    val () = put_str(d, "[[Sayfa#b]]\n")
in
end
