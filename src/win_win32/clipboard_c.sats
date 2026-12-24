%{#
#include <windows.h>
#include <string.h>
%}

(* The calls of Windows for the clipboard and the memory that goes through it. Only the win_win32 directory imports this
   face; what is trusted of Windows is said in window_c.sats. *)
staload "win_win32/win_state.sats"

(* ---- Memory ---- *)

(* The n bytes behind the handle h, which this program must give back or give away; while they are locked they are at an
   address, and are neither. *)
absview GlobalMemory(h:addr,n:int,locked:bool)
absview GlobalBytes(p:addr,n:int)

macdef GMEM_MOVEABLE = $extval(uint, "GMEM_MOVEABLE")

fun GlobalAlloc{n:pos}(
    flags: uint,
    n: size_t(n)
):<!wrt> [h:agez] (option_v(GlobalMemory(h, n, false), h > null) | ptr(h)) = "mac#"
fun GlobalFree{h:agz}{n:nat}(memory: GlobalMemory(h, n, false) | h: ptr(h)):<!wrt> ptr = "mac#"
fun GlobalLock{h:agz}{n:nat}(
    memory: !GlobalMemory(h, n, false) >> GlobalMemory(h, n, p > null) | h: ptr(h)
):<!wrt> #[p:agez] (option_v(GlobalBytes(p, n), p > null) | ptr(p)) = "mac#"
fun GlobalUnlock{h:agz}{p:agz}{n:nat}(
    memory: !GlobalMemory(h, n, true) >> GlobalMemory(h, n, false), bytes: GlobalBytes(p, n) |
    h: ptr(h)
):<!wrt> int = "mac#"
(* How many bytes are there: at least those that were asked for. *)
fun GlobalSize{h:agz}{n:nat}(
    memory: !GlobalMemory(h, n, false) | h: ptr(h)
):<!ref> size_t(n) = "mac#"

fun global_filled{p:agz}{n,k:nat | k <= n}(
    bytes: !GlobalBytes(p, n) | to: ptr(p),
    from: ptr,
    k: size_t(k)
):<!wrt> ptr = "mac#memcpy"
fun global_copied{p:agz}{n,k:nat | k <= n}(
    bytes: !GlobalBytes(p, n) | to: ptr,
    from: ptr(p),
    k: size_t(k)
):<!wrt> ptr = "mac#memcpy"

(* ---- The clipboard ---- *)

(* This window has the clipboard open: no other program gets at it until it is closed. *)
absview ClipboardOpen

macdef CF_UNICODETEXT = $extval(uint, "CF_UNICODETEXT")

fun OpenClipboard{l:agz}(
    rest: !AtRest(l), open: !unit_v >> option_v(ClipboardOpen, r != 0) | window: ptr
):<1> #[r:int] int(r) = "mac#"
fun CloseClipboard{l:agz}(rest: !AtRest(l), open: ClipboardOpen | (**)):<1> int = "mac#"
(* The window that opened it is the owner from now on. *)
fun EmptyClipboard{l:agz}(rest: !AtRest(l), open: !ClipboardOpen | (**)):<1> int = "mac#"
(* The clipboard has the memory from now on, unless the answer is null. *)
fun SetClipboardData{l,h:agz}{n:nat}(
    rest: !AtRest(l), open: !ClipboardOpen, memory: !GlobalMemory(h, n, false) >> option_v(
        GlobalMemory(h, n, false),
        r == null
    ) | format: uint,
    h: ptr(h)
):<1> #[r:agez] ptr(r) = "mac#"
(* The memory stays that of the clipboard: it is lent while the clipboard is open. *)
fun GetClipboardData{l:agz}(rest: !AtRest(l), open: !ClipboardOpen | format: uint):<1> [h:agez;
    n:nat
] (
    option_v((GlobalMemory(h, n, false), GlobalMemory(h, n, false) -<lin,prf> void), h > null) |
    ptr(h)
) = "mac#"
fun GetClipboardOwner():<!ref> ptr = "mac#"
(* The number of a format by its name; 0 when there is none to be had. *)
fun RegisterClipboardFormatW(name: ptr):<!ref,!wrt> uint = "mac#"
