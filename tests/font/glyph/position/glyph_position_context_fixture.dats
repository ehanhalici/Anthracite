#include "font/glyph/position/glyph_position_context_test.hats"
#include "font/opentype/layout/ot_layout_holder.hats"

fun ot_position_graph_parse_t(
    b: !Buf,
    table: !OtLayoutTable(2, 0),
    font: int,
    glyphs: int
): OtPositionGraphRead = let
    val () = buf_index_borrow(b)
    val r = ot_position_graph_parse(b, table, font, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun position_context_failed(): OtPositionGraph = anth_die_box()

fun append_buffer(b: &Buf >> Buf, child: !Buf, index: int): void = let
    val at = (buf_len(b) - 8)
    val () = ot_fixture_put16(b, 16 + (index * 2), at - 14)
in
    ot_fixture_append_tail(b, child)
end

fun append(b: &Buf >> Buf, words: string, index: int): void = let
    val child = ot_fixture_words(words)
    val () = append_buffer(b, child, index)
in
    buf_free(child)
end

fun put_length{n:nat}(b: !BufN(n), value: int): void =
    if bufn_capacity(b) >= 4 then
        bufn_set32(b, 0, airlock_int(value))
    else
        ()

(* The table's length and its glyph definitions follow the table. *)
fun finish(b: Buf, classes: PositionTestClasses): Buf = let
    var b: Buf = b
    val length = (buf_len(b) - 8)
    val g = position_test_fixture("", classes)
    val () = buf_index_var(b)
    val () = put_length(b, length)
    val () = buf_unindex_var(b)
    val () = ot_fixture_append_tail(b, g)
    val () = buf_free(g)
in
    b
end

implement position_context_single(lookup, classes) = let
    var b: Buf = ot_fixture_words("0001 0000 000A 000C 000E 0000 0000 0001 0000")
    val () = append(b, lookup, 0)
in
    finish(b, classes)
end

fun build(first: !Buf, second: string, third: string): Buf = let
    var b: Buf = ot_fixture_words("0001 0000 000A 000C 000E 0000 0000 0003 0000 0000 0000")
    val () = append_buffer(b, first, 0)
    and () = append(b, second, 1)
    and () = append(b, third, 2)
in
    finish(b, TestBaseClasses())
end

implement position_context_fixture(first, second, third) = let
    val root = ot_fixture_words(first)
    val b = build(root, second, third)
    val () = buf_free(root)
in
    b
end

implement position_context_program(which) = let
    val child = context_fixture(which)
    val words =
        case+ context_fixture_mode(which) of
        | ContextPlain() => "0007 0000 0001 0008"
        | ContextChained() => "0008 0000 0001 0008"
    var root: Buf = ot_fixture_words(words)
    val () = ot_fixture_append_tail(root, child)
    val b = build(
        root,
        "0001 0000 0001 0008 0001 0008 0001 0020 0001 0001 0005",
        "0001 0000 0001 0008 0001 0008 0001 0040 0001 0001 0006"
    )
    val () = buf_free(root)
    and () = buf_free(child)
in
    b
end

implement position_context_parse(b, m) =
    case+ ot_layout_parse(
        b,
        position_test_span(b),
        OtPositioning(),
        glyph_metadata_capabilities(m)
    ) of
    | ~LayoutRejected(e) => position_context_failed()
    | ~LayoutAccepted(t) => let
            val result = ot_position_graph_parse_t(b, t, 3, 128)
            val () = ot_layout_dispose(t)
        in
            case+ result of
            | ~PositionGraphRejected(e) => position_context_failed()
            | ~PositionGraphAccepted(g) => g
        end
