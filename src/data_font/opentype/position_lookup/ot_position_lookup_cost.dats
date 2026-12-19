#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_types.sats"
staload "data_font/opentype/position/gpos_mark_ligature_groups.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_types.sats"
staload "data_font/opentype/position_lookup/ot_position_lookup_work.sats"

fn values{n:nat}(c: !OtValueCache(n, n)):<> llint =
    g0int2int_int_llint(ot_value_cache_count(c))
        * g0int2int_int_llint(g0uint2int_size_int(sizeof<OtValueInfo>))

fn anchors{n:nat}(c: !OtAnchorCache(n, n)):<> llint =
    g0int2int_int_llint(ot_anchor_cache_count(c))
        * g0int2int_int_llint(g0uint2int_size_int(sizeof<OtAnchorSlot>))

fn pairs_of{m:nat}(t: !GposPairsOf(m)):<> llint =
    case+ t of
    | PairGlyphsAt(info, sets, c) => let
            val+ GposPairTable(rows, n) = sets
        in
            values(c)
                + g0int2int_int_llint(n)
                    * g0int2int_int_llint(g0uint2int_size_int(sizeof<GposPairSet>))
        end
    | PairClassesAt(info, c) => values(c)
    | PairNoOpClassesAt(info) => 0LL

fn matrix{kind:int}{m:nat}(t: !GposMarkMatrixOf(kind, m)):<> llint = let
    val+ GposMarkMatrixAt(d, info, a, c) = t
in
    anchors(a) + anchors(c)
end

implement ot_position_payload_bytes{m}(p) =
    case+ p of
    | PositionPayloadVacant() => 0LL
    | PositionPayloadSingle(t) => let
            val+ GposSingleAt(info, c) = t
        in
            values(c)
        end
    | PositionPayloadPair(t) => pairs_of(t)
    | PositionPayloadCursive(t) => let
            val+ GposCursiveAt(cov, glyphs, c) = t
        in
            anchors(c)
        end
    | PositionPayloadBase(t) => matrix(t)
    | PositionPayloadMark(t) => matrix(t)
    | PositionPayloadLigature(t) => let
            val+ GposMarkLigatureAt(info, a, groups, c) = t
            val n = gpos_ligature_groups_count(groups)
        in
            anchors(a)
                + anchors(c)
                + g0int2int_int_llint(n)
                    * g0int2int_int_llint(g0uint2int_size_int(sizeof<GposLigatureGroup>))
        end

implement ot_position_payload_charge{m}(p, remaining) = let
    val cost = ot_position_payload_bytes(p) + 1024LL
in
    if cost > remaining then
        false
    else let
        val () = remaining := remaining - cost
    in
        true
    end
end
