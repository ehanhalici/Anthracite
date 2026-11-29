#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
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

implement gsub_ligature_set_in{n,m}(b, info, index) = let
    val i = airlock_int(index)
in
    if i < 0 then
        bad_child()
    else if i >= info.count then
        bad_child()
    else
        ot_optional_child(
            info.span,
            ot_u16n(b, info.span, info.head + 2 * i),
            iadd(info.head, imul(info.count, 2))
        )
end

implement gsub_ligature_rule_in(b, set, index) = let
    val s = ot_span_lift(set)
    val i = airlock_int(index)
in
    if not(ot_span_in(bufn_len(b), s)) then
        bad_child()
    else if s.length < 2 then
        bad_child()
    else if i < 0 then
        bad_child()
    else if i > 65535 then
        bad_child()
    else if 2 + 2 * i + 2 > s.length then
        bad_child()
    else
        ot_optional_child(set, ot_u16n(b, s, 2 + 2 * i), iadd(2, imul(ot_u16n(b, s, 0), 2)))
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
