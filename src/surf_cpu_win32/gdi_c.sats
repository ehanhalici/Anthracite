%{#
#include <windows.h>
%}

(* The calls of Windows (user32, gdi32) that show the processor's frames: surf_cpu_win32.dats alone imports this face.
   The context comes with a linear proof that the call that gives it back takes, so that is done exactly once. *)
staload "foundation/pixel.sats"
staload "surf_cpu_win32/surf_state.sats"

(* An int of a structure of Windows, of which nothing is known. *)
typedef WinInt = [v:int] int(v)

typedef Area = $extype_struct "struct tagRECT" of {
    left = WinInt,
    top = WinInt,
    right = WinInt,
    bottom = WinInt
}

fun GetClientRect(window: ptr, area: &Area >> _):<!ref,!wrt> int = "mac#"

(* The class of the window gives it a context of its own (CS_OWNDC): one is taken when the window opens and held until
   it closes. *)
fun GetDC(window: ptr):<!ref,!wrt> [c:agez] (option_v(ContextHeld(c), c > null) | ptr(c)) = "mac#"
fun ReleaseDC{c:agz}(held: ContextHeld(c) | window: ptr, c: ptr(c)):<!ref,!wrt> int = "mac#"

(* ---- A picture ---- *)

(* h rows of w pixels of 32 bits, the top row first (its height is below 0), a pixel the word 0x00RRGGBB; what the upper
   eight bits hold is not looked at. *)
typedef PictureHeader(w:int,h:int) = $extype_struct "BITMAPINFOHEADER" of {
    biSize = uint,
    biWidth = int(w),
    biHeight = int(~h),
    biPlanes = usint,
    biBitCount = usint,
    biCompression = uint,
    biSizeImage = uint,
    biXPelsPerMeter = WinInt,
    biYPelsPerMeter = WinInt,
    biClrUsed = uint,
    biClrImportant = uint
}

typedef PictureInfo(w:int,h:int) = $extype_struct "BITMAPINFO" of {
    bmiHeader = PictureHeader(w,h)
}

macdef BI_RGB = $extval(uint, "BI_RGB")
macdef DIB_RGB_COLORS = $extval(uint, "DIB_RGB_COLORS")

(* ---- Showing ---- *)

macdef SRCCOPY = $extval(uint, "SRCCOPY")
macdef COLORONCOLOR = $extval(int, "COLORONCOLOR")

(* The h rows from l on, at row y of the window. Windows has read them when this returns. *)
fun SetDIBitsToDevice{c:agz}{l:addr}{w,h,n:pos}(
    held: !ContextHeld(c), size: MUL(h, w, n), pixels: !array_v(uint, l, n) | c: ptr(c),
    x: int,
    y: int,
    w: uint(w),
    h: uint(h),
    from_x: int(0),
    from_y: int(0),
    first: uint(0),
    rows: uint(h),
    from: ptr(l),
    info: &PictureInfo(w, h),
    usage: uint
):<!ref,!wrt> int = "mac#"
(* All of the picture, stretched over an area of the window. *)
fun StretchDIBits{c:agz}{l:addr}{w,h,n:pos}(
    held: !ContextHeld(c), size: MUL(h, w, n), pixels: !array_v(uint, l, n) | c: ptr(c),
    x: int,
    y: int,
    over_w: int,
    over_h: int,
    from_x: int(0),
    from_y: int(0),
    w: int(w),
    h: int(h),
    from: ptr(l),
    info: &PictureInfo(w, h),
    usage: uint,
    how: uint
):<!ref,!wrt> int = "mac#"
fun SetStretchBltMode{c:agz}(held: !ContextHeld(c) | c: ptr(c), mode: int):<!ref,!wrt> int = "mac#"
(* Windows may put off what it is asked to draw; after this the window has it. *)
fun GdiFlush():<!ref,!wrt> int = "mac#"
