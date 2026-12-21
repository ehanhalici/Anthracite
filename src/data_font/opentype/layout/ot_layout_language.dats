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
staload "data_font/opentype/layout/ot_layout_language.sats"
staload "data_font/opentype/layout/ot_layout_work.sats"

(* The required feature word 0xFFFF means none: the flag is tied to the index by the type. *)
fn required_of(word: natLte(65535)):<> OtRecordIndexOf =
    if word != 65535 then
        @{found = true, index = word}
    else
        OT_INDEX_MISS

implement ot_language_info_in{nb,m}{o,l}(b, s) = let
    val cap = bufn_capacity(b)
in
    if s.length < 6 then let
        val () = println!("event=ot_language status=rejected reason=langsys_outside_image")
    in
        @{span = s, count = 0, required = OT_INDEX_MISS}
    end else let
        val count = ot_u16_at(b, s, 4)
        val required = required_of(ot_u16_at(b, s, 2))
    in
        @{span = s, count = count, required = required}
    end
end

(* The feature indices lie inside the span (6 + 2*count <= length): each is a proven read. *)
fun indices_valid
    {n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; c <= 65535; 6 + 2 * c <= l; i <= c}
    .<c-i>.
(b: !BufN(n), s: OtSpanAt(o, l), count: int(c), i: int(i), features: natLte(65535)):<1> bool =
    if i >= count then
        true
    else if ige(ot_u16_at(b, s, 6 + 2 * i), features) then
        false
    else
        indices_valid(b, s, count, i + 1, features)

implement ot_language_work_n(b, s, features, remaining) = let
    val cap = bufn_capacity(b)
    val cap = bufn_capacity(b)
in
    if s.length < 6 then
        Some_vt(ot_error(OtBounds(), s))
    else if ot_u16_at(b, s, 0) != 0 then
        Some_vt(ot_error(OtFormat(), s))
    else let
        val required = ot_u16_at(b, s, 2)
        and count = ot_u16_at(b, s, 4)
    in
        if 6 + 2 * count > s.length then
            Some_vt(ot_error(OtBounds(), s))
        else if not(ot_layout_charge(remaining, count + 1)) then
            Some_vt(ot_error(OtCapacity(), s))
        else if required != 65535 andalso ige(required, features) then
            Some_vt(ot_error(OtReference(), s))
        else if not(indices_valid(b, s, count, 0, features)) then
            Some_vt(ot_error(OtReference(), s))
        else
            None_vt()
    end
end

fn work_bound{n:nat}(
    b: !BufN(n),
    s0: OtSpan,
    features: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError) = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        ot_language_work_n(b, s, features, remaining)
    else
        Some_vt(ot_error(OtBounds(), s0))
end

implement ot_language_work(b, s, features, remaining) = work_bound(b, s, features, remaining)
