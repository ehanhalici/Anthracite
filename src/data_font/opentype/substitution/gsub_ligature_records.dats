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

fun bad_child(): OtChild = let
    val () = println!("event=gsub_ligature status=rejected reason=offset_outside_image")
in
    @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
end

(* The offset words lie inside the span (head + 2*count <= length): a slot below the count is a proven read. *)
implement gsub_ligature_set_at{n,m,c,i}(b, info, index) =
    ot_optional_child(
        info.span,
        ot_u16n(b, info.span, info.head + 2 * index),
        info.head + info.count * 2
    )

(* An index from a caller that has not tied it to the count (the cost walk): below the count or invalid. *)
implement gsub_ligature_set_in{n,m}{i}(b, info, index) =
    if index >= info.count then
        bad_child()
    else
        gsub_ligature_set_at(b, info, index)

implement gsub_ligature_rule_in{n}{i}(b, set, index) = let
    val s = ot_span_lift(set)
in
    if not(ot_span_in(bufn_len(b), s)) then
        bad_child()
    else if s.length < 2 then
        bad_child()
    else if index > 65535 then
        bad_child()
    else if 2 + 2 * index + 2 > s.length then
        bad_child()
    else
        ot_optional_child(set, ot_u16n(b, s, 2 + 2 * index), 2 + ot_u16n(b, s, 0) * 2)
end

fun count_unbound(): [r:nat | r <= 65535] int(r) = let
    val () = println!("event=gsub_ligature status=rejected reason=table_outside_image")
in
    0
end

(* The first word of a present table (rule count of a set, glyph of a rule) lies inside its span. *)
implement gsub_ligature_set_count_in(b, set) =
    case+ set.kind of
    | ChildMissing() => count_unbound()
    | ChildInvalid() => count_unbound()
    | ChildPresent() => let
            val s = ot_span_lift(set.span)
        in
            if not(ot_span_in(bufn_len(b), s)) then
                count_unbound()
            else if s.length < 2 then
                count_unbound()
            else
                ot_u16n(b, s, 0)
        end

implement gsub_ligature_rule_size_in(b, rule) =
    case+ rule.kind of
    | ChildMissing() => count_unbound()
    | ChildInvalid() => count_unbound()
    | ChildPresent() => let
            val s = ot_span_lift(rule.span)
        in
            if not(ot_span_in(bufn_len(b), s)) then
                count_unbound()
            else if s.length < 4 then
                count_unbound()
            else
                ot_u16n(b, s, 2)
        end
