#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"

fun kinds_1(code: int): Option_vt(OtLookupKind(1)) =
    case+ code of
    | 1 => Some_vt(SubSingle())
    | 2 => Some_vt(SubMultiple())
    | 3 => Some_vt(SubAlternate())
    | 4 => Some_vt(SubLigature())
    | 5 => Some_vt(SubContext())
    | 6 => Some_vt(SubChained())
    | 7 => Some_vt(SubExtension())
    | 8 => Some_vt(SubReverse())
    | _ => None_vt()

fun kinds_2(code: int): Option_vt(OtLookupKind(2)) =
    case+ code of
    | 1 => Some_vt(PosSingle())
    | 2 => Some_vt(PosPair())
    | 3 => Some_vt(PosCursive())
    | 4 => Some_vt(PosMarkBase())
    | 5 => Some_vt(PosMarkLigature())
    | 6 => Some_vt(PosMarkMark())
    | 7 => Some_vt(PosContext())
    | 8 => Some_vt(PosChained())
    | 9 => Some_vt(PosExtension())
    | _ => None_vt()

implement ot_lookup_kind_of(domain, code) =
    case+ domain of
    | OtSubstitution() => kinds_1(code)
    | OtPositioning() => kinds_2(code)

implement ot_lookup_kind_code(action) =
    case+ action of
    | SubSingle() => 1
    | SubMultiple() => 2
    | SubAlternate() => 3
    | SubLigature() => 4
    | SubContext() => 5
    | SubChained() => 6
    | SubExtension() => 7
    | SubReverse() => 8
    | PosSingle() => 1
    | PosPair() => 2
    | PosCursive() => 3
    | PosMarkBase() => 4
    | PosMarkLigature() => 5
    | PosMarkMark() => 6
    | PosContext() => 7
    | PosChained() => 8
    | PosExtension() => 9

fun span_unbound(): OtChild = let
    val () = println!("event=ot_lookup status=rejected reason=lookup_list_outside_image")
in
    @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
end

(* The lookup list bound to the image once: its span inside it and the offset of the index inside
   the list; an index outside it (never a validated one) is logged and invalid. *)
fun span_bound{n:nat}(b: !BufN(n), info: OtLayoutInfo, index: int): OtChild = let
    val s = ot_span_lift(info.lookups)
    val i = airlock_int(index)
in
    if not(ot_span_in(bufn_len(b), s)) then
        span_unbound()
    else if i < 0 then
        span_unbound()
    else if i > 65535 then
        span_unbound()
    else if 2 + 2 * i + 2 > s.length then
        span_unbound()
    else
        ot_optional_child(
            info.lookups,
            ot_u16n(b, s, 2 + 2 * i),
            iadd(2, imul(info.lookupCount, 2))
        )
end

implement ot_lookup_span(b, info, index) = span_bound(b, info, index)

fun lookup_unbound(): natLte(65535) = let
    val () = println!("event=ot_lookup status=rejected reason=lookup_outside_image")
in
    0
end

fun count_bound{n:nat}(
    b: !BufN(n),
    s0: OtSpan,
    useMarkSet: bool
): @(natLte(65535), natLte(65535)) = let
    val s = ot_span_lift(s0)
in
    if not(ot_span_in(bufn_len(b), s)) then
        @(lookup_unbound(), 0)
    else if s.length < 6 then
        @(lookup_unbound(), 0)
    else let
        val count = ot_u16n(b, s, 4)
    in
        if useMarkSet then (
            if 6 + 2 * count + 2 > s.length then
                @(lookup_unbound(), 0)
            else
                @(count, ot_u16n(b, s, 6 + 2 * count))
        ) else
            @(count, 0)
    end
end
