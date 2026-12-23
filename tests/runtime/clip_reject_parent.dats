(* A clip popped with the parent of another push (expect_lock_error.cmake): ClipOpen names the
   parent its own push gave. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "core_render/render.sats"

fn rejected_parent(r: !Rend): void = let
    val (pf_outer | outer) = rend_clip_push(r, 0, 0, 64, 64)
    val (pf_inner | _) = rend_clip_push(r, 0, 0, 8, 8)
    val () = rend_clip_pop(pf_inner | r, outer)
in
    rend_clip_pop(pf_outer | r, outer)
end
