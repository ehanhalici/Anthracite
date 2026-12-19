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
staload "data_font/opentype/layout/ot_layout_lookups.sats"

fn kinds_1(code: int):<> Option_vt(OtLookupKind(1)) =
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

fn kinds_2(code: int):<> Option_vt(OtLookupKind(2)) =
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

fn span_unbound{m:nat}():<1> OtChildOf(m) = let
    val () = println!("event=ot_lookup status=rejected reason=lookup_list_outside_image")
in
    @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
end

(* The lookup list is inside the image by its type and the index is a uint16 by its: the offset of the
   index inside the list is the one comparison left, the list's length being a number of the font. *)
implement ot_lookup_span_of{nb,m}{lo,ll,lc,i}(b, lookups, count, index) = let
    val cap = bufn_capacity(b)
in
    if 2 + 2 * index + 2 > lookups.length then
        span_unbound{m}()
    else
        ot_child_at{m,lo,ll}(lookups, ot_u16_at(b, lookups, 2 + 2 * index), 2 + 2 * count)
end
