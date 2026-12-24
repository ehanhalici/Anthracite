(* What the processor's frames in a window of Windows keep between two of them (win_win32/w32_surface.sats). *)
staload "foundation/pixel.sats"
staload "surf_cpu_win32/frame_rows.sats"

(* The right to give back the context of the window. *)
absview ContextHeld(c:addr)

(* The last frame: w x h pixels from l on. The program is not always there to draw when Windows asks for the window, so the frame is
   kept. *)
datavtype Kept =
    | KeptNone
    | {l:agz}{w,h,n:pos | w <= PX_MAX; h <= PX_MAX; n <= FRAME_PIXELS_MAX} KeptFrame of (
          MUL(h, w, n), array_v(uint, l, n), mfree_gc_v(l) | ptr(l),
          int(w),
          int(h),
          int(n)
      )

datavtype SurfState =
    | {c:agz} CPU_SURFACE of (ContextHeld(c) | ptr(c), Kept)
    (* in the place of the surface while a frame is shown *)
    | CPU_SURFACE_OUT of ()
