(* What drawing with the processor in a Wayland window holds besides the window: for each of its places
   (win_wl/wl_surface.sats) the memory the buffer there lies in, and which drawing of the frame it has. *)
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx_cpu/frame_out.sats"
staload "win_wl/wl_surface.sats"

(* The most words one memory has, and the most pixels a frame has: the same number, by the types of
   memory_open and frame_lend. *)
stadef FRAME_WORDS_MAX = MEMORY_WORDS_MAX

macdef FRAME_WORDS_MAX = 268435455

datavtype PlaceKept =
    | KeptNothing of ()
    (* c words, and no buffer over them that a frame could go into *)
    | {c:pos | c <= FRAME_WORDS_MAX} KeptRoom of (Memory(c), int(c))
    (* The first n of c words are the buffer at the place: h rows of w pixels, the frame as it was at the age. *)
    | {c:pos | c <= FRAME_WORDS_MAX}{w,h,n:pos | w <= PX_MAX; h <= PX_MAX; n <= c} KeptFrame of (
          MUL(h, w, n) | Memory(c),
          int(c),
          int(w),
          int(h),
          AgeOfFrame
      )

(* What each place keeps, from place 0 on. *)
datavtype SurfState =
    CPU_SURFACE of (list_vt(PlaceKept, FRAME_PLACES))
