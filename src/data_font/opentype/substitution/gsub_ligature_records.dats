#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"

(* The offset words lie inside the span (head + 2*count <= length): a slot below the count is a proven read. *)
implement gsub_ligature_set_at{n,m,c,i}(b, info, index) =
    ot_optional_child(
        info.span,
        ot_u16_at(b, info.span, info.head + 2 * index),
        info.head + info.count * 2
    )

implement gsub_ligature_set_open{n}(b, set) = let
    val s = ot_span_lift(set.span)
in
    if not(ot_span_in(bufn_len(b), s)) then
        @{held = false, span = @{offset = 0, length = 0}, count = 0}
    else if s.length < 2 then
        @{held = false, span = s, count = 0}
    else let
        val count = ot_u16_at(b, s, 0)
    in
        if 2 + 2 * count > s.length then
            @{held = false, span = s, count = 0}
        else
            @{held = true, span = s, count = count}
    end
end

implement gsub_ligature_rule_at{n,o,l,c,i}(b, set, count, index) =
    ot_child_at{n,o,l}(set, ot_u16_at(b, set, 2 + 2 * index), 2 + 2 * count)

implement gsub_ligature_rule_open{n,o,l}(b, rule) =
    if rule.length < 4 then
        @{held = false, span = rule, size = 0}
    else let
        val size = ot_u16_at(b, rule, 2)
    in
        if size < 1 then
            @{held = false, span = rule, size = 0}
        else if 2 + 2 * size > rule.length then
            @{held = false, span = rule, size = 0}
        else
            @{held = true, span = rule, size = size}
    end
