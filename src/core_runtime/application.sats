staload "ingress/ingress.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"

(* 1: the session ran; 0: the text engine could not start. *)
fun application_run(pf: !Ingress | p: !Plat, r: !Rend): [r:nat | r <= 1] int(r)
