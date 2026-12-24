(* The rows that go to the server lie inside the pixels that come with them (win_x11/x11_picture.sats).
   As it stands this file is accepted; with a row more than the frame has, with a pixel fewer than its
   rows take, or with no row at all it is not. The three are the names given to patsopt with -DATS
   (expect_rows_range.cmake). *)
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win_x11/x11_picture.sats"

#if defined(ONE_ROW_PAST)
#then
macdef last(h) = arith_add(,(h), 1)
#else
macdef last(h) = ,(h)

#endif
#if defined(FEWER_PIXELS)
#then
stadef HELD(n:int) = n - 1
#else
stadef HELD(n:int) = n

#endif
#if defined(NO_ROW)
#then
#define FIRST_OF_TWO 2
#else
#define FIRST_OF_TWO 1
#endif

(* The last row of a frame of two. *)
fn rows_put_from{l:addr}{w,h,n:int | h == 2; 4 * n <= I32_MAX}(
    size: MUL(h, w, n), pixels: !array_v(uint, l, HELD(n)) | dpy: ptr,
    into: !Picture(w, h),
    first: ptr(l),
    h: int(h)
):<1> void = x11_rows_put(size, pixels | dpy, into, first, FIRST_OF_TWO, last(h))
