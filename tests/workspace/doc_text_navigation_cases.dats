#include "font/native/ownership/font_native_test.hats"
#include "./../support/test_compare.hats"
#include "support/test_errors.hats"
staload "foundation/arith.sats"
staload "data_ast/document/doc.sats"
staload "core_runtime/work_publish.sats"
#include "support/test_nat.hats"

fun bytes(s: string): Buf = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val n = (
        case+ strlen_of(s) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    val bn = bufn_make(max(n, 1))

    fun copy{c,k,j:nat} .<k>. (left: int(k), s: string, b: !BufN(c), i: int(j)): void =
        if left = 0 then
            ()
        else if i < bufn_capacity(b) then let
            val () = bufn_set(b, i, cstr_byte(s, i))
        in
            copy(left - 1, s, b, i + 1)
        end else
            ()
in
    let
        val () = copy(n, s, bn, 0)
        var b = buf_index_close(bn)
        val () = buf_extend(b, n)
    in
        b
    end
end

(* The walks over [st, en) with both ends parsed against the text; ~1 for an end outside it. *)
fun cps{n,t:nat}(d: !DocOf(n, t), st: int, en: int): int = let
    val t1 = doc_text_len(d) + 1
in
    case+ text_ix(t1, airlock_int(st)) of
    | @{found = false, at = _} => ~1
    | @{found = true, at = s} =>
        case+ text_ix(t1, airlock_int(en)) of
        | @{found = false, at = _} => ~1
        | @{found = true, at = e} => doc_codepoints(d, s, e)
end

fun after_cps{n,t:nat}(d: !DocOf(n, t), st: int, en: int, k: int): int = let
    val t1 = doc_text_len(d) + 1
in
    case+ text_ix(t1, airlock_int(st)) of
    | @{found = false, at = _} => ~1
    | @{found = true, at = s} =>
        case+ text_ix(t1, airlock_int(en)) of
        | @{found = false, at = _} => ~1
        | @{found = true, at = e} => doc_advance_cps(d, s, e, test_nat(k))
end

fun valid(): Nat = let
    var d: Doc = doc_open()
    val b = bytes("Aİب😀Z")
    val () = doc_insert_buf(d, b)
    val ok =
        ieq(cps(d, 0, 10), 5)
            andalso ieq(after_cps(d, 0, 10, 1), 1)
            andalso ieq(after_cps(d, 0, 10, 2), 3)
            andalso ieq(after_cps(d, 0, 10, 3), 5)
            andalso ieq(after_cps(d, 0, 10, 4), 9)
            andalso ieq(after_cps(d, 0, 10, 5), 10)
    val () = doc_set_caret_move(d, 3)
    val space = bytes(" ")
    val () = doc_insert_buf(d, space)
    val gap_ok =
        ieq(cps(d, 0, 11), 6)
            andalso ieq(after_cps(d, 0, 11, 4), 6)
            andalso ieq(after_cps(d, 4, 11, 1), 6)
    val () = buf_free(space)
    val () = buf_free(b)
    val () = pending_work_publish(doc_free(d))
in
    if ok andalso gap_ok then 0 else 1
end

fun malformed(): Nat = let
    var d: Doc = doc_open()
    val bn = bufn_make(2)
    val () = bufn_set(bn, 0, 226)
    val () = bufn_set(bn, 1, 130)
    val () = bufn_set_len(bn, 2)
    val b = buf_index_close(bn)
    val () = doc_insert_buf(d, b)
    val ok = ieq(cps(d, 0, 2), 1) andalso ieq(after_cps(d, 0, 2, 1), 2)
    val () = buf_free(b)
    val () = pending_work_publish(doc_free(d))
in
    if ok then 0 else 1
end

(* A stray continuation byte is one byte, forward and back; a lead byte cut short by an ASCII
   byte is one byte (the old Doc step took every lead below 0xE0 as two bytes and swallowed the
   next byte after a stray 0x80). Text: A 0x80 B, then 0xE2 A. *)
fun cp_next_at{n,t:nat}(d: !DocOf(n, t), at: int): int =
    case+ text_ix(doc_text_len(d) + 1, airlock_int(at)) of
    | @{found = true, at = p} => doc_cp_next(d, p)
    | @{found = false, at = _} => ~1

fun cp_prev_at{n,t:nat}(d: !DocOf(n, t), at: int): int =
    case+ text_ix(doc_text_len(d) + 1, airlock_int(at)) of
    | @{found = true, at = p} => doc_cp_prev(d, p)
    | @{found = false, at = _} => ~1

fun stray_boundaries(): Nat = let
    var d: Doc = doc_open()
    val bn = bufn_make(5)
    val () = bufn_set(bn, 0, 0x41)
    val () = bufn_set(bn, 1, 0x80)
    val () = bufn_set(bn, 2, 0x42)
    val () = bufn_set(bn, 3, 0xE2)
    val () = bufn_set(bn, 4, 0x41)
    val () = bufn_set_len(bn, 5)
    val b = buf_index_close(bn)
    val () = doc_insert_buf(d, b)
    val len = doc_text_len(d)
    val ok =
        ieq(len, 5)
            andalso ieq(cp_next_at(d, 0), 1)
            andalso ieq(cp_next_at(d, 1), 2)
            andalso ieq(cp_next_at(d, 2), 3)
            andalso ieq(cp_next_at(d, 3), 4)
            andalso ieq(cp_next_at(d, 5), 5)
            andalso ieq(cp_prev_at(d, 5), 4)
            andalso ieq(cp_prev_at(d, 4), 3)
            andalso ieq(cp_prev_at(d, 3), 2)
            andalso ieq(cp_prev_at(d, 2), 1)
            andalso ieq(cp_prev_at(d, 1), 0)
            andalso ieq(cp_prev_at(d, 0), 0)
    val () = buf_free(b)
    val () = pending_work_publish(doc_free(d))
in
    if ok then 0 else 1
end

(* Paragraph motion over: a b (empty) (blanks) c d (empty) e. Line starts: 0 2 4 5 8 10 12 13, end 14. *)
fun para_doc(): Doc = let
    var d: Doc = doc_open()
    val b = bytes("a\nb\n\n  \nc\nd\n\ne")
    val () = doc_insert_buf(d, b)
    val () = buf_free(b)
in
    d
end

fun para_down_at(d: &Doc >> Doc, from: int): int = let
    val () = doc_set_caret_move(d, test_nat(from))
    val () = doc_para_down_move(d)
in
    doc_caret(d)
end

fun para_up_at(d: &Doc >> Doc, from: int): int = let
    val () = doc_set_caret_move(d, test_nat(from))
    val () = doc_para_up_move(d)
in
    doc_caret(d)
end

fun para_motion(): Nat = let
    var d: Doc = para_doc()
    val down =
        ieq(para_down_at(d, 0), 4)
            andalso ieq(para_down_at(d, 3), 4)
            andalso ieq(para_down_at(d, 4), 12)
            andalso ieq(para_down_at(d, 5), 12)
            andalso ieq(para_down_at(d, 9), 12)
            andalso ieq(para_down_at(d, 12), 14)
            andalso ieq(para_down_at(d, 14), 14)
    val up =
        ieq(para_up_at(d, 14), 12)
            andalso ieq(para_up_at(d, 13), 12)
            andalso ieq(para_up_at(d, 12), 5)
            andalso ieq(para_up_at(d, 10), 5)
            andalso ieq(para_up_at(d, 5), 0)
            andalso ieq(para_up_at(d, 4), 0)
            andalso ieq(para_up_at(d, 0), 0)
    val () = doc_set_caret_move(d, 14)
    val () = doc_para_up_select(d)
    val sel_up = ieq(doc_caret(d), 12) andalso ieq(doc_anchor(d), 14)
    val () = doc_set_caret_move(d, 4)
    val () = doc_para_down_select(d)
    val sel_down = ieq(doc_caret(d), 12) andalso ieq(doc_anchor(d), 4)
    val () = pending_work_publish(doc_free(d))
in
    if down andalso up andalso sel_up andalso sel_down then
        0
    else
        1
end

(* A selection is deleted by doc_delete and doc_backspace alike (Shift+Delete, Shift+Backspace
   resolve to them), not only the byte after / before the caret. *)
fun selection_delete(): Nat = let
    var d: Doc = doc_open()
    val b = bytes("abcdef")
    val () = doc_insert_buf(d, b)
    val () = doc_set_caret_move(d, 1)
    val () = doc_set_caret_extend(d, 4)
    val () = doc_delete(d)
    val del_ok = ieq(doc_text_len(d), 3) andalso ieq(doc_caret(d), 1)
    val () = doc_set_caret_move(d, 0)
    val () = doc_set_caret_extend(d, 2)
    val () = doc_backspace(d)
    val back_ok = ieq(doc_text_len(d), 1) andalso ieq(doc_caret(d), 0)
    val () = buf_free(b)
    val () = pending_work_publish(doc_free(d))
in
    if del_ok andalso back_ok then 0 else 1
end

implement native_doc_navigation_cases() = let
    val before = mem_live()
    val errors: Nat =
        (valid() + malformed() + stray_boundaries() + para_motion() + selection_delete())
    val balanced = ieq(before, mem_live())
    val result: Nat = (errors + test_miss(balanced))
    val () = println!("event=native_doc_navigation errors=", result, " balanced=", balanced)
in
    result
end
