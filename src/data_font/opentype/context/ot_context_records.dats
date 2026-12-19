#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/context/ot_context_work.sats"
#include "foundation/arith_strict.hats"

fn bad_child{n:nat}():<1> OtChildSzOf(n) = let
    val () = println!("event=ot_context status=rejected reason=offset_outside_span")
in
    @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
end

(* The offset word of a set lies inside its table once the table is bound; one outside it
   (never a validated table) is logged and the child is invalid. *)
implement ot_context_set{n,o,l,m}(b, sp, info, index) = let
    val w = ot_u16_row(b, sp, info.setHeader + 2 * index)
in
    if w.ok then
        ot_child_at{n,o,l}(sp, w.value, info.floor)
    else
        bad_child{n}()
end

(* The set holds its count words (its caller compared them with the span once), so the offset word of
   a rule is a proven read. *)
implement ot_context_rule{n,o,l,c,i}(b, set, count, index) =
    ot_child_at{n,o,l}(set, ot_u16_at(b, set, 2 + 2 * index), 2 + 2 * count)
