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
): [r:int | r >= ~1; r < n] int(r) =
    if is_kind(doc_node_kind_at(d, i), KTask) then
        i
    else let
        val [p:int] p = airlock_int(doc_node_parent_at(d, i))
    in
        if p >= 0 then
            (if p < i then find_task_node_up(d, p) else ~1)
        else
            ~1
    end

fun toggle_fold_at{nD1,tD1:nat}(d: !DocOf(nD1, tD1), off: int): void = let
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
            else (
                case+ doc_region_row(d, reg) of
                | ~Some_vt(row) => toggle_fold_at(d, row.offset)
                | ~None_vt() => ()
            )
        end
end

fun deep_toggle_one{nD1,tD1:nat}{r,nreg:int | r <= nreg} .<nreg-r>. (
    d: !DocOf(nD1, tD1),
    r: int(r),
    nreg: int(nreg),
    owner_l: int,
    fend_l: int,
    target_coll: int
): void =
    if r >= nreg then
        ()
    else (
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
    )

fun toggle_region_subtree{nD1,tD1:nat}(d: !DocOf(nD1, tD1), reg: int): void =
    if reg < 0 then
        ()
    else (
        case+ doc_region_row(d, reg) of
        | ~Some_vt(row) => let
                val target_coll = (if fold_has(d, row.offset) then 0 else 1): int
                val nreg = doc_region_count(d)
                val [nr:int] nr = airlock_int(nreg)
                val () =
                    if nr >= 0 then
                        deep_toggle_one(d, 0, nr, row.owner, row.fend, target_coll)
                    else
                        ()
                val () = d_bump_ver(d)
            in
                doc_compute_foldability(d)
            end
        | ~None_vt() => ()
    )

implement doc_toggle_deep(d, i0) = let
    val n = doc_node_count(d)
in
    case+ node_ix(n, i0) of
    | @{found = false, at = _} => ()
    | @{found = true, at = k} =>
        toggle_region_subtree(d, doc_line_region(d, doc_line_of(d, doc_node_start_at(d, k))))
end

(* The box "[x]" in [p, en): both brackets are bytes below the text length t. *)
fun task_box_find_left{n,t:nat}{p:nat}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    tl: int(t),
    en: int,
    p: int(p)
): [r:int | r >= ~1] int(r) =
    if left = 0 then
        ~1
    else if ige(p, en) then
        ~1
    else if p + 2 >= tl then
        ~1
    else if ieq(doc_byte_at(d, p), CHAR_LBRACKET) andalso ieq(doc_byte_at(d, p + 2), CHAR_RBRACKET)
    then
        p + 1
    else
        task_box_find_left(left - 1, d, tl, en, p + 1)

fun task_box_find{n,t:nat}(d: !DocOf(n, t), en: int, st: int): [r:int | r >= ~1] int(r) = let
    val [p:int] p = airlock_int(st)
in
    if p >= 0 then
        task_box_find_left(walk_left(st, en), d, doc_text_len(d), en, p)
    else
        ~1
end

fun task_next_state(cur: int): int = task_mark_byte(task_next_mark(task_mark_of(cur)))

fun replace_task_mark(d: &Doc >> Doc, pos: int, nxt: int): void = let
    var nb = buf_make(REPLACE_TASK_MARK_BUFFER_INITIAL_BYTES)
    val () = buf_push(nb, nxt)
    val () = doc_set_caret_move(d, pos)
    val () = doc_set_caret_extend(d, iadd(pos, 1))
    val () = doc_delete(d)
    val () = doc_insert_buf(d, nb, 1)
in
    buf_free(nb)
end

(* The task box position and the byte in it; none when the node is not a task or has no box. *)
fun task_box_target{n,t:nat}(d: !DocOf(n, t), i0: int): Option_vt(@(int, int)) = let
    val n = doc_node_count(d)
in
    case+ node_ix(n, i0) of
    | @{found = false, at = _} => None_vt()
    | @{found = true, at = k0} => (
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
                    | @{found = true, at = q} => Some_vt(@(pos, doc_byte_at(d, q)))
                end
        )
end

implement doc_toggle_task(d, i0) =
    case+ task_box_target(d, i0) of
    | ~None_vt() => ()
    | ~Some_vt(pc) => let
            val @(pos, cur) = pc
        in
            replace_task_mark(d, pos, task_next_state(cur))
        end

implement column_w(avail) = let
    val a = airlock_int(avail)
in
    if a < 720 then a else if a > 850 then 850 else a
end

implement column_x(pane, avail) = iadd(pane, idiv(isub(avail, column_w(avail)), 2))

implement readable_col_w(avail, lh) =
    if ilt(avail, 720) then
        avail
    else if ile(lh, 26) then
        imin(850, avail)
    else let
        val target = imax(850, imul(lh, 32))
        val max_fit = imax(imin(850, avail), isub(avail, 64))
    in
        imin(target, max_fit)
    end

implement readable_col_x(pane, avail, lh) =
    iadd(pane, idiv(isub(avail, readable_col_w(avail, lh)), 2))

fun has_kind_left{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    nn: int(n),
    k: NodeKind,
    i: int(i)
): int =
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

fun has_kind{n,t:nat}(d: !DocOf(n, t), k: NodeKind, i0: int): int = let
    val nn = doc_node_count(d)
    val [i:int] i = airlock_int(i0)
in
    if i >= 0 then
        (if i <= nn then has_kind_left(d, nn, k, i) else 0)
    else
        0
end

fun put_str(d: &Doc >> Doc, s: string): void = doc_insert(d, c_str_ptr(s), c_strlen(s))

fun fill_paras_left{k:nat} .<k>. (left: int(k), d: &Doc >> Doc, i: int): void =
    if left = 0 then
        ()
    else (
        if ige(i, 100) then
            ()
        else let
            val () = put_str(d, "paragraf\n\n")
        in
            fill_paras_left(left - 1, d, iadd(i, 1))
        end
    )

fun fill_paras(d: &Doc >> Doc, i: int): void = fill_paras_left(walk_left(i, 100), d, i)

fun first_heading_left{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    nn: int(n),
    i: int(i)
): [r:int | r >= ~1; r < n] int(r) =
    if i >= nn then
        ~1
    else if is_kind(doc_node_kind_at(d, i), KH1) then
        i
    else
        first_heading_left(d, nn, i + 1)

fun first_heading{n,t:nat}(d: !DocOf(n, t), i0: int): [r:int | r >= ~1; r < n] int(r) = let
    val nn = doc_node_count(d)
    val [i:int] i = airlock_int(i0)
in
    if i >= 0 then (
        if i <= nn then
            first_heading_left(d, nn, i)
        else
            ~1
    ) else
        ~1
end

fun selftest_gap_check(d: &Doc >> Doc): int = let
    val () = put_str(d, "ab")
    val () = doc_left_move(d)
    val () = doc_backspace(d)
in
    (
        if ieq(doc_text_len(d), 1) andalso byte_is(d, 0, 98) andalso ieq(doc_caret(d), 0) then
            1
        else
            0
    )
end

fun selftest_fill_markdown(d: &Doc >> Doc): void = let
    val () = doc_right_move(d)
    val () = put_str(
        d,
        "\n# Baslik\n\n- madde\n- [ ] gorev\n- [x] bitti\n\n> alinti\n\n```\nkod\n```\n\n| a | b |\n| --- | --- |\n| 1 | 2 |\n\n[[Sayfa|ad]] ![[Resim.png]] #etiket/alt ==vurgu== $x$ $$y$$\n\n[^1]: not\n"
    )
    val () = put_str(d, "[[Sayfa#b]]\n")
in
end
