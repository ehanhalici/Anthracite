(* A clip that is pushed and never popped (expect_lock_error.cmake): ClipOpen is linear. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "core_render/render.sats"

fn rejected_leak(r: !Rend): void = let
    val (pf_clip | _) = rend_clip_push(r, 0, 0, 8, 8)
in
    rend_rect(r, 0, 0, 8, 8, 0xFFFFFFFFu)
end
