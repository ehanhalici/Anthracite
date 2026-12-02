#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_records.sats"
staload "data_font/opentype/layout/ot_layout_tags.sats"
staload "data_font/opentype/layout/ot_layout_language.sats"

implement ot_script_select(b, info, tag) = let
    val found = ot_record_find_in(b, info.scripts, tag)
in
    if found.found then
        ot_record_child_at(b, info.scripts, found.index)
    else let
        val fallback = ot_record_find_in(b, info.scripts, ot_tag_default())
    in
        if fallback.found then
            ot_record_child_at(b, info.scripts, fallback.index)
        else
            @{kind = ChildMissing(), span = @{offset = 0, length = 0}}
    end
end

fun default_unbound(): OtChild = let
    val () = println!("event=ot_language status=rejected reason=script_outside_image")
in
    @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
end

(* The script table lies inside the image and holds its default offset and language count. *)
fun default_bound{n:nat}(b: !BufN(n), script: OtChild): OtChild =
    case+ script.kind of
    | ChildMissing() => script
    | ChildInvalid() => script
    | ChildPresent() => let
            val s = ot_span_lift(script.span)
        in
            if not(ot_span_in(bufn_len(b), s)) then
                default_unbound()
            else if s.length < 4 then
                default_unbound()
            else
                ot_optional_child(script.span, ot_u16n(b, s, 0), 4 + 6 * ot_u16n(b, s, 2))
        end

implement ot_language_default(b, script) = default_bound(b, script)

fun named_bound{n:nat}(b: !BufN(n), script: OtChild, tag: OtTag): OtChild =
    case+ script.kind of
    | ChildMissing() => script
    | ChildInvalid() => script
    | ChildPresent() => let
            val r = ot_record_list_in(b, script.span, 4)
            val found = ot_record_find_in(b, r, tag)
        in
            if found.found then
                ot_record_child_at(b, r, found.index)
            else
                default_bound(b, script)
        end

implement ot_language_named(b, script, tag) = let
    val () = buf_index_borrow(b)
    val r = named_bound(b, script, tag)
    val () = buf_unindex_borrow(b)
in
    r
end
