staload "core_platform/platform.sats"
staload "core_render/render.sats"

(* 1: the session ran; 0: the text engine could not start. *)
fun application_run(p: !Plat, r: !Rend): [r:nat | r <= 1] int(r)
