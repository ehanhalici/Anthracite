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

implement ot_script_select_of{nb,m}(b, scripts, tag) = let
    val found = ot_record_find_in{nb,m}(b, scripts, tag)
in
    if found.found then
        ot_record_child_at{nb,m}(b, scripts, found.index)
    else let
        val fallback = ot_record_find_in{nb,m}(b, scripts, ot_tag_default())
    in
        if fallback.found then
            ot_record_child_at{nb,m}(b, scripts, fallback.index)
        else
            @{kind = ChildMissing(), span = @{offset = 0, length = 0}}
    end
end

fn default_unbound{m:nat}():<1> OtChildOf(m) = let
    val () = println!("event=ot_language status=rejected reason=script_outside_image")
in
    @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
end

(* The script table holds its default offset and language count. *)
fn default_of{nb,m:nat}{o,l:nat | o + l <= m; o + l <= SZ_MAX; m <= nb}(
    b: !BufN(nb),
    s: OtSpanAt(o, l)
):<1> OtChildOf(m) =
    if s.length < 4 then
        default_unbound{m}()
    else let
        val offset = ot_u16_at(b, s, 0)
        val count = ot_u16_at(b, s, 2)
    in
        ot_child_at{m,o,l}(s, offset, 4 + 6 * count)
    end

(* The script table lies inside the image by its type. *)
implement ot_language_default_of{nb,m}(b, script) = let
    val cap = bufn_capacity(b)
in
    case+ script.kind of
    | ChildMissing() => script
    | ChildInvalid() => script
    | ChildPresent() => default_of{nb,m}(b, script.span)
end

implement ot_language_named_of{nb,m}(b, script, tag) = let
    val cap = bufn_capacity(b)
    val cap = bufn_capacity(b)
in
    case+ script.kind of
    | ChildMissing() => script
    | ChildInvalid() => script
    | ChildPresent() => let
            val r = ot_record_list_at{nb,m}(b, script.span, 4)
            val found = ot_record_find_in{nb,m}(b, r, tag)
        in
            if found.found then
                ot_record_child_at{nb,m}(b, r, found.index)
            else
                default_of{nb,m}(b, script.span)
        end
end
