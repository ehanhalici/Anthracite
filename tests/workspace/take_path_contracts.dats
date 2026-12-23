#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_ast/document/doc.sats"
staload "core_runtime/work_publish.sats"
staload "data_ast/syntax/ast_dump.sats"
staload "ui_workspace/render/ui_render.sats"
staload "ui_workspace/common/ui_common.sats"
staload "os/cstr.sats"

(* The path take_path gives for every link, wiki link, image and embed of a note: "<kind>=<path>;"
   in node order. Pins the result for the nodes without a destination child (an empty wiki
   target, an unclosed link or image), which the path reader answers from the node's own text. *)

fun is_path_kind(k: NodeKind): bool =
    is_kind(k, KLink) orelse is_kind(k, KWiki) orelse is_kind(k, KImage) orelse is_kind(k, KEmbed)

fun append_paths{n,t,i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    i: int(i),
    count: int(n),
    out: &Buf >> Buf
): void =
    if i < count then let
        val k = doc_node_kind_at(d, i)
        val () =
            if is_path_kind(k) then let
                var rel = buf_make(0)
                val () = take_path(d, i, rel)
                val () = buffer_append_string(out, kind_name(k))
                val () = buffer_append_string(out, "=")
                val () = buffer_append_all(out, rel)
                val () = buffer_append_string(out, ";")
                val () = buf_free(rel)
            in
            end else
                ()
    in
        append_paths(d, i + 1, count, out)
    end else
        ()

fun report(b: !Buf, source: string): bool = let
    val () = buf_terminate(b)
    val () = println!("event=take_path_mismatch source=", source, " got=", buf_cstr(b))
in
    false
end

fun same(b: !Buf, source: string, expected: string): bool = let
    val got = buf_len(b)
in
    if (
        case+ strlen_of(expected) of
        | ~StrlenFits(n) => ieq(got, n)
        | ~StrlenTooLong() => false
    )
        andalso buf_has_str_at(b, 0, expected)
    then
        true
    else
        report(b, source)
end

fun check(source: string, expected: string): int = let
    var d: Doc = doc_open()
    var input = buf_make(0)
    var out = buf_make(0)
    val () = buffer_append_string(input, source)
    val n = buf_len(input)
    val () = doc_insert_buf(d, input)
    val count = doc_node_count(d)
    val () = append_paths(d, 0, count, out)
    val ok = same(out, source, expected)
    val () = pending_work_publish(doc_free(d))
    val () = buf_free(input)
    val () = buf_free(out)
in
    if ok then 0 else 1
end

fun cases(): int =
    check("[[Note]]", "Wiki=Note;")
        + check("[[Note|alias]]", "Wiki=Note;")
        + check("[[|alias]]", "Wiki=;")
        + check("[[#h]]", "Wiki=;")
        + check("[[Note#h]]", "Wiki=Note;")
        + check("[[#h|alias]]", "Wiki=;")
        + check("[a](b.md)", "Link=b.md;")
        + check("[a]()", "Link=;")
        + check("[a](", "Link=;")
        + check("[a(b](", "Link=b;")
        + check("[a [[b]] c](", "Wiki=b;")
        + check("[a](b", "Link=b;")
        + check("![a](b.png)", "Image=b.png;")
        + check("![a](", "Image=;")
        + check("![a(b](", "Image=b;")
        + check("![a(b", "Image=b;")
        + check("![a", "Image=;")
        + check("![[x.png]]", "Image=x.png;")
        + check("![[|alias]]", "Embed=;")
        + check("![[#h]]", "Embed=;")
        + check("![[", "")
        + check("[[", "")
        + check("[[a", "Wiki=a;")

implement main0() = let
    val before = mem_live()
    val errors = cases()
    val balanced = ieq(before, mem_live())
    val () = println!("event=take_path_contracts errors=", errors, " balanced=", balanced)
in
    if igt(errors, 0) orelse not(balanced) then
        exit(1)
    else
        ()
end
