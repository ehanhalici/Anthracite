#include "font/glyph/substitution/glyph_substitution_cache_test.hats"
#include "support/test_errors.hats"
staload "os/files.sats"
staload "os/cstr.sats"
#include "font/opentype/layout/ot_layout_holder.hats"

fun ot_substitution_graph_parse_t(
    b: !Buf,
    table: !OtLayoutTable(1, 0),
    font: int,
    glyphs: int
): OtSubstitutionGraphRead = let
    val () = buf_index_borrow(b)
    val r = ot_substitution_graph_parse(b, table, font, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun graph(b: !Buf, t: !OtLayoutTable(1, 0), glyphs: int): Nat =
    case+ ot_substitution_graph_parse_t(b, t, 3, glyphs) of
    | ~SubstitutionGraphRejected(e) => let
            val () = println!("event=substitution_font_cache reason=rejected offset=", e.offset)
        in
            1
        end
    | ~SubstitutionGraphAccepted(g) => let
            val () = ot_substitution_graph_dispose(g)
        in
            0
        end

fun layout(b: !Buf, span: OtSpan, glyphs: int): Nat =
    case+ ot_layout_parse(
        b,
        span,
        OtSubstitution(),
        @{classes = true, attachments = true, markSets = WORD16_MAX_VALUE}
    ) of
    | ~LayoutRejected(e) => 1
    | ~LayoutAccepted(t) => let
            val error = graph(b, t, glyphs)
            val () = ot_layout_dispose(t)
        in
            error
        end

fun face(f: !SfntFace): Nat = let
    val+ SfntFace(b, info, _) = f
in
    case+ sfnt_info_table(info, TableGsub()) of
    | ~NoSfntTable() => 1
    | ~HasSfntTable(span) => layout(b, span, info.glyphs)
end

fun font(path: string): Nat =
    case+ sfnt_open_read(text_file_read(path)) of
    | ~RejectedSfnt(e) => 1
    | ~LoadedSfnt(f) => let
            val error = face(f)
            val () = sfnt_dispose(f)
        in
            error
        end

implement substitution_cache_fonts(latin, arabic) = font(latin) + font(arabic)
