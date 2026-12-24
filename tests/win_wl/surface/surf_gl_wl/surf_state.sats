(* What the surface of the tests keeps (tests/win_wl/wl_test_surface.dats): it stands in for the one of
   src/surf_gl_wl, whose name it has, because the tests of the window look for it first. *)
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win_wl/wl_shared_memory.sats"
staload "win_wl/wl_surface.sats"

(* The memory of a place, for a frame of that size. *)
datavtype PlaceMemory =
    | NoMemory of ()
    | {c:pos | c <= SHARED_WORDS_MAX}{w,h:pos | w <= PX_MAX; h <= PX_MAX} OfSize of (
          MUL(h, w, c) | Memory(c),
          int(c),
          int(w),
          int(h)
      )

datavtype SurfState =
    TEST_SURFACE of @{first = PlaceMemory, second = PlaceMemory}
