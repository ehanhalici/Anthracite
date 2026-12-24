%{#
#include <fcntl.h>
#include <gbm.h>
#include <unistd.h>
%}

(* The buffers of the graphics card, by the calls of GBM as they answer, and the two calls that open and close
   the card's render node. The units of surf_gl_wl alone import this face. What is behind each right is told
   in surf_gl_wl/surf_state.sats. *)
staload "os_posix/descriptor.sats"
staload "win_wl/wl_surface.sats"
staload "surf_gl_wl/surf_state.sats"

(* ---- The device ---- *)

macdef O_RDWR = $extval(uint, "O_RDWR")
macdef O_CLOEXEC = $extval(uint, "O_CLOEXEC")

(* Opens what path names; the right to the descriptor comes with one, and only then. *)
fun os_open(
    pf: !unit_v >> option_v(FdHeld(d), d >= 0) | path: string,
    flags: uint
):<!wrt> #[d:int] int(d) = "mac#open"
(* The descriptor is gone whatever the answer. *)
fun os_close{d:nat}(pf: FdHeld(d) | fd: int(d)):<!wrt> int = "mac#close"

(* The device has the right to the descriptor, or there is no device and the right is back. *)
dataview DeviceMaking(addr,int) =
    | {l:agz}{d:int} DeviceMade(l, d) of GbmDevice(l, d, 0)
    | {d:int} DeviceNotMade(null, d) of FdHeld(d)

fun gbm_create_device{d:nat}(
    pf: FdHeld(d) | fd: int(d)
):<!wrt> [l:agez] (DeviceMaking(l, d) | ptr(l)) = "mac#"
(* The descriptor can be closed from now on, and not before. *)
fun gbm_device_destroy{l:agz}{d:int}(
    held: GbmDevice(l, d, 0) | device: ptr(l)
):<!wrt>(FdHeld(d) | void) = "mac#"

(* ---- Surfaces ---- *)

(* The name of the format, as the compositor has it too (fourcc): 0x00RRGGBB in a word. *)
macdef GBM_FORMAT_XRGB8888 = $extval(uint, "GBM_FORMAT_XRGB8888")
(* The same pixels with alpha in the byte the other leaves out. The card draws into these, for a blur mixes by the
   alpha that is under it (gfx_gl/shader_sources.sats); the compositor is told of the format without. *)
macdef GBM_FORMAT_ARGB8888 = $extval(uint, "GBM_FORMAT_ARGB8888")
macdef GBM_BO_USE_RENDERING = $extval(uint, "GBM_BO_USE_RENDERING")

(* m things are there after a call that makes one more when it answers an address, where n were before. *)
stadef is_made(p:addr,n:int,m:int) = (p > null && m == n + 1) || (p == null && m == n)

(* In how many planes the card keeps pixels that lie so; ~1 when it does not know the modifier. *)
fun gbm_device_get_format_modifier_plane_count{l:agz}{d,n:int}(
    held: !GbmDevice(l, d, n) | device: ptr(l),
    format: uint,
    modifier: Wide
):<!wrt> int = "mac#"

(* A surface whose buffers lie in one of the count ways, which the driver chooses; or null. *)
fun gbm_surface_create_with_modifiers2{l:agz}{d,n:int}{c:pos | c <= CARD_MODIFIERS_MAX}(
    held: !GbmDevice(l, d, n) >> GbmDevice(l, d, m) | device: ptr(l),
    w: uint,
    h: uint,
    format: uint,
    modifiers: &(@[Wide][CARD_MODIFIERS_MAX]),
    count: uint(c),
    flags: uint
):<!wrt> #[s:agez; m:int | is_made(s,n,m)] (
    option_v(GbmSurface(s, l, 0, false), s > null) | ptr(s)
) = "mac#"
(* The same in a way that only the driver knows. *)
fun gbm_surface_create{l:agz}{d,n:int}(
    held: !GbmDevice(l, d, n) >> GbmDevice(l, d, m) | device: ptr(l),
    w: uint,
    h: uint,
    format: uint,
    flags: uint
):<!wrt> #[s:agez; m:int | is_made(s,n,m)] (
    option_v(GbmSurface(s, l, 0, false), s > null) | ptr(s)
) = "mac#"
fun gbm_surface_destroy{s,l:agz}{d,n:int}(
    device: !GbmDevice(l, d, n) >> GbmDevice(l, d, n - 1), held: GbmSurface(s, l, 0, false) |
    surface: ptr(s)
):<!wrt> void = "mac#"

(* ---- A frame ---- *)

(* A buffer is free for the frame that is given next: one frame's worth of it. *)
absview BufferFree(s:addr)
(* A frame was given, and is not locked yet. *)
absview FrameGiven(s:addr)

(* Not 0 when one is free. *)
fun gbm_surface_has_free_buffers{s,l:agz}{k:int}(
    held: !GbmSurface(s, l, k, true), free: !unit_v >> option_v(BufferFree(s), r != 0) |
    surface: ptr(s)
):<!wrt> #[r:int] int(r) = "mac#"

(* The buffer of the frame that was given last, or null. NVIDIA's driver waits here until the card has drawn
   it; where it does not, the kernel makes the reader wait (measured with a reader in another process: NVIDIA
   615.78.08, and Mesa 26.1.8 on amdgpu). Nothing else has to wait for the card, then. *)
fun gbm_surface_lock_front_buffer{s,l:agz}{k:nat | k < FRAMES_OUT_MAX}(
    held: !GbmSurface(s, l, k, true) >> GbmSurface(s, l, m, true), given: FrameGiven(s) |
    surface: ptr(s)
):<!wrt> #[b:agez; m:int | is_made(b,k,m)] (option_v(GbmBuffer(b, s), b > null) | ptr(b)) = "mac#"
fun gbm_surface_release_buffer{s,b,l:agz}{k:int}(
    held: !GbmSurface(s, l, k, true) >> GbmSurface(s, l, k - 1, true), buffer: GbmBuffer(b, s) |
    surface: ptr(s),
    bo: ptr(b)
):<!wrt> void = "mac#"

(* ---- What a buffer is ---- *)

(* A new descriptor of the buffer, or ~1. *)
fun gbm_bo_get_fd{b,s:agz}(
    held: !GbmBuffer(b, s), given: !unit_v >> option_v(FdHeld(d), d >= 0) | bo: ptr(b)
):<!wrt> #[d:int] int(d) = "mac#"
fun gbm_bo_get_plane_count{b,s:agz}(held: !GbmBuffer(b, s) | bo: ptr(b)):<!wrt> int = "mac#"
(* The bytes of a row of the first plane. *)
fun gbm_bo_get_stride{b,s:agz}(held: !GbmBuffer(b, s) | bo: ptr(b)):<!wrt> uint = "mac#"
(* Where the plane begins. *)
fun gbm_bo_get_offset{b,s:agz}(
    held: !GbmBuffer(b, s) | bo: ptr(b),
    plane: int(0)
):<!wrt> uint = "mac#"
fun gbm_bo_get_modifier{b,s:agz}(held: !GbmBuffer(b, s) | bo: ptr(b)):<!wrt> Wide = "mac#"
