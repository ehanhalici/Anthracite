(* The OpenGL device over the current context (the src/surf_gl_ directories). *)
staload "gfx_gpu/gpu_dev.sats"

(* What its backend holds of it, between two calls. *)
vtypedef GlDevice = GpuDev

datavtype GlOpening =
    | GlReady of GpuDev
    (* a program did not compile or link (logged) *)
    | GlRefused of ()

(* The programs, and room on the card for a full batch. *)
fun gl_device_open(): GlOpening

(* Another device in place of one whose context is gone, and with it every name it had; the same one, which draws
   nothing, when there is no other (logged). *)
fun gl_device_anew(gone: GlDevice): GlDevice
