staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"

(* 1: the session ran; 0: the text engine could not start. vault is the first argument
   of the command line when one was given (ingress_args). *)
fun application_run(
    pf: !Ingress | p: !Plat,
    r: !Rend,
    vault: Option_vt(string)
):<1> [r:nat | r <= 1] int(r)
