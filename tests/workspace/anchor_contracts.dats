#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "data_ast/document/doc.sats"
staload "core_runtime/work_publish.sats"
staload "data_ast/document/doc_anchor.sats"
#include "support/test_line_ix.hats"

fun bytes(text: string): Buf = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val length = (
        case+ strlen_of(text) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    val bn = bufn_make(max(length, 1))

    fun fill{c,n,i:nat} .<n>. (left: int(n), b: !BufN(c), i: int(i)): void =
        if left = 0 then
            ()
        else if i < bufn_capacity(b) then let
            val () = bufn_set(b, i, cstr_byte(text, i))
        in
            fill(left - 1, b, i + 1)
        end else
            ()
in
    let
        val () = fill(length, bn, 0)
        var buffer = buf_index_close(bn)
        val () = buf_extend(buffer, length)
    in
        buffer
    end
end

fun expect{nD1,tD1:nat}(d: !DocOf(nD1, tD1), label: string, first: int, last: int): int = let
    val anchor = bytes(label)
    val target = doc_resolve_anchor(d, anchor)
    val () = buf_free(anchor)
    val finish: int =
        if last < doc_nlines(d) then
            doc_line_start(d, doc_line_ix(d, last))
        else
            doc_text_len(d)
    val start: int = doc_line_start(d, doc_line_ix(d, first))
    val correct =
        target.found
            andalso ieq(target.start, start)
            andalso ile(target.finish, finish)
            andalso igt(target.finish, doc_line_start(d, doc_line_ix(d, last - 1)))
    val actual_start: int = target.start
    val actual_finish: int = target.finish
    val found: bool = target.found
    val () =
        if correct then
            ()
        else
            println!(
                "event=anchor_mismatch label=",
                label,
                " start=",
                actual_start,
                " finish=",
                actual_finish
            )
in
    if correct then 0 else 1
end

fun missing{nD1,tD1:nat}(d: !DocOf(nD1, tD1), label: string): int = let
    val anchor = bytes(label)
    val target = doc_resolve_anchor(d, anchor)
    val () = buf_free(anchor)
in
    if target.found then 1 else 0
end

fun changes(d: &Doc >> Doc): int = let
    val inserted = bytes("intro\n\n")
    val length = buf_len(inserted)
    val () = doc_set_caret_move(d, 0)
    val () = doc_insert_buf(d, inserted)
    val () = buf_free(inserted)
in
    expect(d, "^abc", 5, 7) + expect(d, "Same", 4, 18)
end

fun cases(d: &Doc >> Doc): int = let
    val source = bytes(
        "literal Same\n\n# Same\nline one\nline two ^abc\n\nOther\ntext ^abcd\n\nmulti one\nmulti two\n\n^stand\n\n## Child\ninside\n# Next\nend\n```\ncode ^fake\n```\n"
    )
    val length = buf_len(source)
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    val blocks = expect(d, "^abc", 3, 5) + expect(d, "^abcd", 6, 8) + expect(d, "^stand", 9, 11)
    val headings = expect(d, "Same", 2, 16) + expect(d, "Child", 14, 16)
    val rejected = missing(d, "^ab") + missing(d, "^fake") + missing(d, "Sam")
in
    blocks + headings + rejected + changes(d)
end

implement main0() = let
    val before = mem_live()
    var document: Doc = doc_open()
    val errors = cases(document)
    val () = pending_work_publish(doc_free(document))
    val balanced = ieq(before, mem_live())
    val () = println!("event=anchor_contracts errors=", errors, " balanced=", balanced)
in
    if igt(errors, 0) orelse not(balanced) then
        exit(1)
    else
        ()
end
