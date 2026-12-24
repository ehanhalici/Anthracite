(* The OpenGL device over the current context (the src/surf_gl_ directories). *)
staload "gfx_gpu/gpu_dev.sats"

datavtype GlOpening =
    | GlReady of GpuDev
    (* a program did not compile or link (logged) *)
    | GlRefused of ()

(* The programs, and room on the card for a full batch. *)
fun gl_device_open(): GlOpening
