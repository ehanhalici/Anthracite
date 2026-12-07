#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_header.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup.sats"
staload "font/glyph/position/glyph_position_font_contracts.sats"
#include "font/opentype/layout/ot_layout_holder.hats"

fun ot_lookup_header_parse_t{kind:int}(
    b: !Buf,
    span: OtSpan,
    domain: OtLayoutDomain(kind)
): OtLookupHeaderRead(kind) = let
    val () = buf_index_borrow(b)
    val r = ot_lookup_header_parse(b, span, domain)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_lookup_span_t(b: !Buf, info: OtLayoutInfo, index: int): OtChild = let
    val () = buf_index_borrow(b)
    val r = ot_lookup_span(b, info, index)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_position_lookup_parse_t(b: !Buf, span: OtSpan, glyphs: int): OtPositionLookupRead = let
    val () = buf_index_borrow(b)
    val r = ot_position_lookup_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun position_font_init_failed(): GlyphPositioned(0) = anth_die_box()

fun position_font_lookup_failed(): OtPositionLookup = anth_die_box()

implement position_font_initialized(face, run, ppem) =
    case+ glyph_position_initialize(face, run, ppem, ppem) of
    | ~PositionInitialized(p) => p
    | ~PositionRejected(run, s) => let
            val () = glyph_run_dispose(run)
        in
            position_font_init_failed()
        end

fun cached(b: !Buf, info: SfntInfo, h: OtLayoutInfo, index: int): OtPositionLookup = let
    val child = ot_lookup_span_t(b, h, index)
in
    case+ child.kind of
    | ChildMissing() => position_font_lookup_failed()
    | ChildInvalid() => position_font_lookup_failed()
    | ChildPresent() => (
            case+ ot_position_lookup_parse_t(b, child.span, info.glyphs) of
            | ~PositionLookupRejected(e) => position_font_lookup_failed()
            | ~PositionLookupAccepted(t) => t
        )
end

implement position_font_lookup(b, info, index) =
    case+ sfnt_info_table(info, TableGpos()) of
    | ~NoSfntTable() => position_font_lookup_failed()
    | ~HasSfntTable(s) => (
            case+ ot_layout_header_parse(b, s) of
            | ~HeaderRejected(e) => position_font_lookup_failed()
            | ~HeaderAccepted(h) => cached(b, info, h, index)
        )
