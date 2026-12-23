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

(* The script list's rows lie inside it by its type: the searches are proven reads. *)
implement ot_script_select_of{nb,m}(b, scripts, tag) = let
    val found = ot_record_find_n(b, scripts, tag)
in
    if found.found then
        ot_record_child_n(b, scripts, found.index)
    else let
        val fallback = ot_record_find_n(b, scripts, ot_tag_default())
    in
        if fallback.found then
            ot_record_child_n(b, scripts, fallback.index)
        else
            @{kind = ChildMissing(), span = @{offset = 0, length = 0}}
    end
end

(* A script shorter than its head has no language system a plan takes: the plan rejects the child. *)
fn default_unbound{m:nat}():<> OtChildOf(m) =
    @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}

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

(* A child whose span is shorter than the head is no language system: the length is compared once here. *)
implement ot_language_of{m}(child) = let
    val s = child.span
in
    case+ child.kind of
    | ChildMissing() => @{kind = LanguageMissing(), span = s}
    | ChildInvalid() => @{kind = LanguageOutside(), span = s}
    | ChildPresent() =>
        if s.length < 6 then
            @{kind = LanguageOutside(), span = s}
        else
            @{kind = LanguagePresent(), span = s}
end
