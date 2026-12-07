#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_single.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pairs.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/opentype/position/gpos_cursive.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_work.sats"

implement ot_position_payload_parse{nb}(b, s, glyphs, a) =
    case+ a of
    | PosSingle() => (
            case+ gpos_single_parse_bound(b, s, glyphs) of
            | ~PositionSingleBoundRejected(e) => PositionPayloadRejected(e)
            | ~PositionSingleBoundAccepted(t) => PositionPayloadAccepted(PositionPayloadSingle(t))
        )
    | PosPair() => (
            case+ gpos_pair_parse_bound(b, s, glyphs) of
            | ~PairBoundRejected(e) => PositionPayloadRejected(e)
            | ~PairBoundAccepted(t) => PositionPayloadAccepted(PositionPayloadPair(t))
        )
    | PosCursive() => (
            case+ gpos_cursive_parse_bound(b, s, glyphs) of
            | ~CursiveBoundRejected(e) => PositionPayloadRejected(e)
            | ~CursiveBoundAccepted(t) => PositionPayloadAccepted(PositionPayloadCursive(t))
        )
    | PosMarkBase() => (
            case+ gpos_mark_matrix_parse_bound(b, s, glyphs, MarkToBase()) of
            | ~MarkMatrixBoundRejected(e) => PositionPayloadRejected(e)
            | ~MarkMatrixBoundAccepted(t) => PositionPayloadAccepted(PositionPayloadBase(t))
        )
    | PosMarkLigature() => (
            case+ gpos_mark_ligature_parse_bound(b, s, glyphs) of
            | ~MarkLigatureBoundRejected(e) => PositionPayloadRejected(e)
            | ~MarkLigatureBoundAccepted(t) => PositionPayloadAccepted(PositionPayloadLigature(t))
        )
    | PosMarkMark() => (
            case+ gpos_mark_matrix_parse_bound(b, s, glyphs, MarkToMark()) of
            | ~MarkMatrixBoundRejected(e) => PositionPayloadRejected(e)
            | ~MarkMatrixBoundAccepted(t) => PositionPayloadAccepted(PositionPayloadMark(t))
        )
    | PosContext() => PositionPayloadRejected(ot_error(OtUnsupported(), s))
    | PosChained() => PositionPayloadRejected(ot_error(OtUnsupported(), s))
    | PosExtension() => PositionPayloadRejected(ot_error(OtUnsupported(), s))

implement ot_position_payload_resolve{nb}(b, s, glyphs, a) =
    case+ a of
    | PosExtension() => (
            case+ ot_extension_parse(b, s, OtPositioning()) of
            | ~ExtensionRejected(e) => PositionPayloadRejected(e)
            | ~ExtensionAccepted(t) => ot_position_payload_parse(b, t.span, glyphs, t.action)
        )
    | PosSingle() => ot_position_payload_parse(b, s, glyphs, a)
    | PosPair() => ot_position_payload_parse(b, s, glyphs, a)
    | PosCursive() => ot_position_payload_parse(b, s, glyphs, a)
    | PosMarkBase() => ot_position_payload_parse(b, s, glyphs, a)
    | PosMarkLigature() => ot_position_payload_parse(b, s, glyphs, a)
    | PosMarkMark() => ot_position_payload_parse(b, s, glyphs, a)
    | PosContext() => ot_position_payload_parse(b, s, glyphs, a)
    | PosChained() => ot_position_payload_parse(b, s, glyphs, a)

implement ot_position_payload_dispose(p) =
    case+ p of
    | ~PositionPayloadVacant() => ()
    | ~PositionPayloadSingle(t) => gpos_single_dispose_of(t)
    | ~PositionPayloadPair(t) => gpos_pair_dispose_of(t)
    | ~PositionPayloadCursive(t) => gpos_cursive_dispose_of(t)
    | ~PositionPayloadBase(t) => gpos_mark_matrix_dispose_of(t)
    | ~PositionPayloadLigature(t) => gpos_mark_ligature_dispose_of(t)
    | ~PositionPayloadMark(t) => gpos_mark_matrix_dispose_of(t)

(* Vacant is the transient placeholder of an array_exch loan: it has no action of its own, so
   the caller's fallback action applies. *)
implement ot_position_payload_action(p, fallback) =
    case+ p of
    | PositionPayloadVacant() => fallback
    | PositionPayloadSingle(t) => PosSingle()
    | PositionPayloadPair(t) => PosPair()
    | PositionPayloadCursive(t) => PosCursive()
    | PositionPayloadBase(t) => PosMarkBase()
    | PositionPayloadLigature(t) => PosMarkLigature()
    | PositionPayloadMark(t) => PosMarkMark()
