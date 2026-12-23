#include "font/native/ownership/font_native_test.hats"
#include "./../support/test_compare.hats"
#include "support/test_errors.hats"
#include "support/test_font_files.hats"
#include "support/test_nat.hats"
staload "foundation/arith.sats"
staload "data_ast/document/doc.sats"
staload "core_runtime/work_publish.sats"
staload "data_ast/editing/doc_source_edit.sats"
staload "data_font/native/ownership/font_source_grapheme.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/font_text_types.sats"
staload "data_text/grapheme/source_grapheme.sats"
staload "ui_workspace/visual/source_navigation.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
#include "support/test_nat.hats"

fun failed(): int = anth_die_int()

fun bytes(s: string): Buf = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val n = (
        case+ strlen_of(s) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    val bn = bufn_make(max(n, 1))

    fun copy{c,k,j:nat} .<k>. (left: int(k), i: int(j), b: !BufN(c), s: string): void =
        if left = 0 then
            ()
        else if i < bufn_capacity(b) then let
            val () = bufn_set(b, i, cstr_byte(s, i))
        in
            copy(left - 1, i + 1, b, s)
        end else
            ()
in
    let
        val () = copy(n, 0, bn, s)
        var b = buf_index_close(bn)
        val () = buf_extend(b, n)
    in
        b
    end
end

fun score(ok: bool): Nat = test_miss(ok)

fun caret{nD1,tD1:nat}(d: !DocOf(nD1, tD1), c: int, a: int): Nat =
    test_miss(ieq(doc_caret(d), c) andalso ieq(doc_anchor(d), a))

fun edit(f: !Font, d: &Doc >> Doc, e: SourceEdit, scratch: &Buf >> _): void =
    if doc_source_edit(f, d, e, scratch) then
        ()
    else let
        val n = failed()
    in
        seen_int(airlock_int(n)) (* failed() aborts; the int only types the branch *)
    end

fun query(
    f: !Font,
    b: !Buf,
    at: Nat,
    expected: @{previous = int, lower = int, upper = int, next = int}
): Nat =
    case+ font_source_grapheme_query(f, b, at) of
    | ~None_vt() => 1
    | ~Some_vt(v) => test_miss(ieq(v.previous, expected.previous)
            andalso ieq(v.lower, expected.lower)
            andalso ieq(v.upper, expected.upper)
            andalso ieq(v.next, expected.next))

fun cluster{fuel:nat} .<fuel>. (
    fuel: int(fuel),
    f: !Font,
    d: &Doc >> Doc,
    b: !Buf,
    start: int,
    stop: int,
    i: Nat,
    scratch: &Buf >> _,
    acc: Nat
): Nat =
    if ige(i, stop) then
        acc
    else if fuel = 0 then
        acc + 1
    else let
        val errors: Nat =
            query(f, b, i, @{previous = start, lower = start, upper = stop, next = stop})
        val () = doc_set_caret_move(d, i)
        val () = edit(f, d, SourceLeft(), scratch)
        val left = caret(d, start, start)
        val () = doc_set_caret_move(d, i)
        val () = edit(f, d, SourceRight(), scratch)
        val right = caret(d, stop, stop)
    in
        cluster(fuel - 1, f, d, b, start, stop, i + 1, scratch, acc + errors + left + right)
    end

fun cluster_checked(
    count: int,
    f: !Font,
    d: &Doc >> Doc,
    b: !Buf,
    start: int,
    stop: int,
    scratch: &Buf >> Buf
): Nat = let
    val n = airlock_int(count)
in
    (* the stop position is never before the start: an inverted pair (count below one) is a failure *)
    if n > 0 then cluster(n, f, d, b, start, stop, test_nat(start) + 1, scratch, 0) else 1
end

fun steps{fuel:nat} .<fuel>. (
    fuel: int(fuel),
    f: !Font,
    d: &Doc >> Doc,
    b: !Buf,
    positions: List0_vt(int),
    start: int,
    scratch: &Buf >> _,
    acc: Nat
): Nat =
    if fuel = 0 then let
        val () = list_vt_free(positions)
    in
        acc + 1
    end else
        case+ positions of
        | ~list_vt_nil() => acc
        | ~list_vt_cons(stop, tail) => let
                val () = doc_set_caret_move(d, test_nat(start))
                val () = edit(f, d, SourceRight(), scratch)
                val right = caret(d, stop, stop)
                val () = edit(f, d, SourceLeft(), scratch)
                val left = caret(d, start, start)
                val () = edit(f, d, SourceSelectRight(), scratch)
                val shifted = caret(d, stop, start)
                val () = edit(f, d, SourceSelectLeft(), scratch)
                val reversed = caret(d, start, start)
                val inside = cluster_checked((stop - start) + 1, f, d, b, start, stop, scratch)
            in
                steps(
                    fuel - 1,
                    f,
                    d,
                    b,
                    tail,
                    stop,
                    scratch,
                    acc + right + left + shifted + reversed + inside
                )
            end

fun steps_checked(
    count: int,
    f: !Font,
    d: &Doc >> Doc,
    b: !Buf,
    positions: List0_vt(int),
    scratch: &Buf >> Buf
): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then
        steps(n, f, d, b, positions, 0, scratch, 0)
    else let
        val () = list_vt_free(positions)
    in
        1
    end
end

fun sample(f: !Font, s: string, positions: List0_vt(int)): Nat = let
    val b = bytes(s)
    var d: Doc = doc_open()
    var scratch = buf_make(1)
    val () = doc_insert_buf(d, b)
    val errors: Nat = steps_checked(list_vt_length(positions) + 1, f, d, b, positions, scratch)
    val () = doc_set_caret_move(d, 0)
    val () = edit(f, d, SourceLeft(), scratch)
    val first = caret(d, 0, 0)
    val () = doc_set_caret_move(d, buf_len(b))
    val () = edit(f, d, SourceRight(), scratch)
    val last = caret(d, buf_len(b), buf_len(b))
    val () = buf_free(scratch)
    val () = pending_work_publish(doc_free(d))
    val () = buf_free(b)
in
    errors + first + last
end

fun samples(f: !Font): Nat =
    sample(f, "İŞ", $list_vt{int}(3, 6))
        + sample(f, "بَّت", $list_vt{int}(6, 8))
        + sample(f, "👩🏽‍💻X", $list_vt{int}(15, 16))
        + sample(f, "🇹🇷🇦🇧🇨", $list_vt{int}(8, 16, 20))
        + sample(f, "a\r\nb\n", $list_vt{int}(1, 3, 4, 5))
        + sample(f, "", list_vt_nil())

fun erased(f: !Font, s: string, at: int, e: SourceEdit, start: int, stop: int): Nat = let
    val b = bytes(s)
    var d: Doc = doc_open()
    var scratch = buf_make(1)
    val () = doc_insert_buf(d, b)
    val () = doc_set_caret_move(d, test_nat(at))
    val () = edit(f, d, e, scratch)
    val deleted = caret(d, start, start) + score(ieq(doc_text_len(d), buf_len(b) - (stop - start)))
    val () = doc_undo(d)
    val undone = caret(d, at, at) + score(ieq(doc_text_len(d), buf_len(b)))
    val () = doc_redo(d)
    val redone = caret(d, start, start)
    val () = buf_free(scratch)
    val () = pending_work_publish(doc_free(d))
    val () = buf_free(b)
in
    deleted + undone + redone
end

fun deletions(f: !Font): Nat =
    erased(f, "AİZ", 2, SourceBackspace(), 1, 4)
        + erased(f, "AİZ", 3, SourceDelete(), 1, 4)
        + erased(f, "AİZ", 4, SourceBackspace(), 1, 4)
        + erased(f, "AİZ", 1, SourceDelete(), 1, 4)
        + erased(f, "a\r\nb", 3, SourceBackspace(), 1, 3)
        + erased(f, "a\r\nb", 1, SourceDelete(), 1, 3)
        + erased(f, "a\r\nb", 2, SourceDelete(), 1, 3)
        + erased(f, "a\r\nb", 2, SourceBackspace(), 1, 3)

fun byte_at_is{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, v: int): bool =
    case+ text_ix(doc_text_len(d), airlock_int(p)) of
    | @{found = false, at = _} => false
    | @{found = true, at = q} => ieq(doc_byte_at(d, q), v)

fun selection(f: !Font, a: int, c: int, e: SourceEdit): Nat = let
    val b = bytes("İŞZ")
    var d: Doc = doc_open()
    var scratch = buf_make(1)
    val () = doc_insert_buf(d, b)
    val () = doc_set_caret_move(d, test_nat(a))
    val () = doc_set_caret_extend(d, test_nat(c))
    val () = edit(f, d, e, scratch)
    val deleted = caret(d, 0, 0) + score(ieq(doc_text_len(d), 1) andalso byte_at_is(d, 0, 90))
    val () = doc_undo(d)
    val undone = caret(d, c, c) + score(ieq(doc_text_len(d), 7))
    val () = doc_redo(d)
    val redone = caret(d, 0, 0)
    val () = buf_free(scratch)
    val () = pending_work_publish(doc_free(d))
    val () = buf_free(b)
in
    deleted + undone + redone
end

fun collapse(f: !Font): Nat = let
    val b = bytes("İŞZ")
    var d: Doc = doc_open()
    var scratch = buf_make(1)
    val () = doc_insert_buf(d, b)
    val () = doc_set_caret_move(d, 1)
    val () = doc_set_caret_extend(d, 5)
    val () = edit(f, d, SourceLeft(), scratch)
    val left = caret(d, 0, 0)
    val () = doc_set_caret_move(d, 5)
    val () = doc_set_caret_extend(d, 1)
    val () = edit(f, d, SourceRight(), scratch)
    val right = caret(d, 6, 6)
    val () = doc_set_caret_move(d, 1)
    val () = edit(f, d, SourceSelectRight(), scratch)
    val anchor = caret(d, 3, 1)
    val () = edit(f, d, SourceSelectLeft(), scratch)
    val preserved = caret(d, 0, 1)
    val () = buf_free(scratch)
    val () = pending_work_publish(doc_free(d))
    val () = buf_free(b)
in
    left + right + anchor + preserved
end

fun malformed(f: !Font): Nat = let
    val bn = bufn_make(4)
    val () = bufn_set(bn, 0, 226)
    val () = bufn_set(bn, 1, 130)
    val () = bufn_set(bn, 2, 65)
    val () = bufn_set(bn, 3, 128)
    var b = buf_index_close(bn)
    val () = buf_extend(b, 4)
    var d: Doc = doc_open()
    var scratch = buf_make(1)
    val () = doc_insert_buf(d, b)
    val errors: Nat = steps(4, f, d, b, $list_vt{int}(2, 3, 4), 0, scratch, 0)
    val () = doc_set_caret_move(d, 1)
    val () = edit(f, d, SourceDelete(), scratch)
    val intact = test_miss(ieq(doc_text_len(d), 2)
        andalso byte_at_is(d, 0, 65)
        andalso byte_at_is(d, 1, 128))
    val () = buf_free(scratch)
    val () = pending_work_publish(doc_free(d))
    val () = buf_free(b)
in
    errors + intact
end

fun relocated(f: !Font): Nat = let
    val b = bytes("İبَّZ")
    val space = bytes(" ")
    var d: Doc = doc_open()
    var scratch = buf_make(1)
    val () = doc_insert_buf(d, b)
    val () = doc_set_caret_move(d, 2)
    val () = doc_insert_buf(d, space)
    val () = doc_delete_range(d, 2, 3)
    val errors: Nat = steps(4, f, d, b, $list_vt{int}(3, 9, 10), 0, scratch, 0)
    val () = buf_free(scratch)
    val () = pending_work_publish(doc_free(d))
    val () = buf_free(space)
    val () = buf_free(b)
in
    errors
end

fun marks{c,n,i:nat | 1 + 2 * (n + i) <= c} .<n>. (left: int(n), b: !BufN(c), i: int(i)): void =
    if left = 0 then
        ()
    else let
        val () = bufn_set(b, 1 + 2 * i, 204)
        val () = bufn_set(b, 2 + 2 * i, 135)
    in
        marks(left - 1, b, i + 1)
    end

fun stress(f: !Font): Nat = let
    val bn = bufn_make(200002)
    val () = bufn_set(bn, 0, 73)
    val () = marks(100000, bn, 0)
    val () = bufn_set(bn, 200001, 90)
    var b = buf_index_close(bn)
    val () = buf_extend(b, 200002)
    val before = mem_live()
    val a = query(f, b, 100000, @{previous = 0, lower = 0, upper = 200001, next = 200001})
    val z = query(f, b, 200001, @{previous = 0, lower = 200001, upper = 200001, next = 200002})
    val balanced = ieq(before, mem_live())
    val () = buf_free(b)
in
    a + z + score(balanced)
end

fun inactive(): Nat = let
    val f = font_open()
    var d: Doc = doc_open()
    var scratch = buf_make(1)
    val b = bytes("İ")
    val () = doc_insert_buf(d, b)
    val active = doc_source_edit(f, d, SourceBackspace(), scratch)
    val errors: Nat = caret(d, 3, 3) + score(not(active) andalso ieq(doc_text_len(d), 3))
    val () = font_free(f)
    val () = pending_work_publish(doc_free(d))
    val () = buf_free(b)
    val () = buf_free(scratch)
in
    errors
end

fun first_length(ts: !Tabs): int =
    case+ ts of
    | TNil() => ~1
    | TCons(d, path, title, scroll, rest) => doc_text_len(d)

fun dispatch(f: !Font): Nat = let
    val b = bytes("بَّZ")
    var d: Doc = doc_open()
    var scratch = buf_make(1)
    val () = doc_insert_buf(d, b)
    val () = doc_set_caret_move(d, 0)
    val ts = TCons(d, bytes(""), bytes(""), 0LL, TNil())
    val (ts, cmd) = tabs_source_edit(f, ts, 0, CMD_CARET_RIGHT(), scratch)
    val moved = test_miss(is_cmd(cmd, CMD_NONE()) andalso ieq(tabs_caret(ts, 0), 6))
    val (ts, cmd) = tabs_source_edit(f, ts, 0, CMD_SELECT_LEFT(), scratch)
    val selected = test_miss(is_cmd(cmd, CMD_NONE()) andalso ieq(tabs_caret(ts, 0), 0))
    val (ts, cmd) = tabs_source_edit(f, ts, 0, CMD_DELETE(), scratch)
    val deleted = test_miss(is_cmd(cmd, CMD_NONE()) andalso ieq(first_length(ts), 1))
    val (ts, cmd) = tabs_source_edit(f, ts, 0, CMD_WORD_RIGHT(), scratch)
    val untouched = test_miss(is_cmd(cmd, CMD_WORD_RIGHT()))
    val () = pending_work_publish(tabs_free(ts))
    val () = buf_free(scratch)
    val () = buf_free(b)
in
    moved + selected + deleted + untouched
end

extern fun native_source_edit_cases(f: !Font): Nat = "ext#native_source_edit_cases"

implement native_source_edit_cases(f) = let
    val before = mem_live()
    val errors: Nat =
        samples(f)
            + deletions(f)
            + selection(f, 1, 5, SourceDelete())
            + selection(f, 5, 1, SourceBackspace())
            + collapse(f)
            + malformed(f)
            + relocated(f)
            + stress(f)
            + inactive()
            + dispatch(f)
    val balanced = ieq(before, mem_live())
    val result: Nat = errors + score(balanced)
    val () = println!("event=native_source_edit errors=", result, " balanced=", balanced)
in
    result
end

extern fun native_source_edit_cpu(
    generated: string,
    source: string
): int = "ext#native_source_edit_cpu"

implement native_source_edit_cpu(generated, source) = let
    val before = mem_live()
    val f = font_open()
    val enabled = font_text_enable(f, @{generated = generated, source = source})
    val errors = (
        case+ enabled of
        | ~FontTextEnabled() => native_source_edit_cases(f)
        | ~FontTextAlreadyEnabled() => 1
        | ~FontTextAssetsFailed(e) => 1
    ): Nat
    val () = font_free(f)
in
    errors + score(ieq(before, mem_live()))
end
