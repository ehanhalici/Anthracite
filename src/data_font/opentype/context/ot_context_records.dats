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

fun bad_child{n:nat}(): OtChildOf(n) = let
    val () = println!("event=ot_context status=rejected reason=offset_outside_span")
in
    @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
end

(* The offset word of a set or rule lies inside its table once the table is bound; one outside it
   (never a validated table) is logged and the child is invalid. *)
implement ot_context_set{n,o,l,m}(b, sp, info, index) = let
    val w = ot_u16_row(b, sp, iadd(info.setHeader, imul(index, 2)))
in
    if w.ok then
        ot_child_dyn{n,o,l}(sp, w.value, info.floor)
    else
        bad_child{n}()
end

implement ot_context_rule{n,o,l}(b, set, index) = let
    val cw = ot_u16_row(b, set, 0)
    val w = ot_u16_row(b, set, iadd(2, imul(index, 2)))
in
    if not(cw.ok) then
        bad_child{n}()
    else if not(w.ok) then
        bad_child{n}()
    else
        ot_child_dyn{n,o,l}(set, w.value, iadd(2, imul(cw.value, 2)))
end
