%{#
#include <windows.h>
%}

(* The calls of Windows (user32, kernel32) for the window, its messages and its keys; the clipboard is in
   clipboard_c.sats. Only the win_win32 directory imports this face.

   What is trusted of Windows, as its documentation says it:
   - the window function runs in the thread that made the window, and only inside a call that asks here for AtRest
     (win_win32/win_state.sats) or before the cell is tied to the window: GetPropW lends the cell only so;
   - the pointer that comes with WM_GETMINMAXINFO and WM_DPICHANGED is of the structure named here. *)
staload "win_win32/win_state.sats"

(* The two messages that bring a structure this window reads: WM_GETMINMAXINFO, WM_DPICHANGED. *)
stadef MESSAGE_LIMITS = 36
stadef MESSAGE_PLACE = 736

(* ---- Words ---- *)

(* An int of a structure of Windows, of which nothing is known. *)
typedef WinInt = [v:int] int(v)

(* The same eight bytes, read as a pointer or as a number: what a message brings is both. *)
typedef PointerWord = $extype_struct "FILE_SEGMENT_ELEMENT" of {
    Buffer = ptr,
    Alignment = ullint
}

(* The lower half of eight bytes. *)
typedef LongWord = $extype_struct "ULARGE_INTEGER" of {
    LowPart = uint,
    QuadPart = ullint
}

typedef Point = $extype_struct "struct tagPOINT" of {
    x = WinInt,
    y = WinInt
}

typedef Rect = $extype_struct "struct tagRECT" of {
    left = WinInt,
    top = WinInt,
    right = WinInt,
    bottom = WinInt
}

(* The number of the last failure, for the log. *)
fun GetLastError():<!ref> uint = "mac#"

(* ---- The window function ---- *)

typedef SizeLimits = $extype_struct "struct tagMINMAXINFO" of {
    ptMinTrackSize = Point
}

(* What is at the pointer of a message: of the two that bring a structure this window reads, that structure; of any
   other, nothing is claimed. *)
dataview MessageHolds(m:int,p:addr) =
    | {p:addr} HoldsLimits(MESSAGE_LIMITS, p) of (SizeLimits @ p)
    | {p:addr} HoldsPlace(MESSAGE_PLACE, p) of (Rect @ p)
    | {m:int | m != MESSAGE_LIMITS; m != MESSAGE_PLACE}{p:addr} HoldsUnread(m, p) of ()

typedef WindowFunction =
    {m:nat}{p:addr}(!MessageHolds(m, p) | ptr, uint(m), ullint, ptr(p)) -<fun1> llint

typedef WindowClass = $extype_struct "WNDCLASSEXW" of {
    cbSize = uint,
    style = uint,
    lpfnWndProc = WindowFunction,
    cbClsExtra = WinInt,
    cbWndExtra = WinInt,
    hInstance = ptr,
    hIcon = ptr,
    hCursor = ptr,
    hbrBackground = ptr,
    lpszMenuName = ptr,
    lpszClassName = ptr,
    hIconSm = ptr
}

macdef CS_VREDRAW = $extval(uint, "CS_VREDRAW")
macdef CS_HREDRAW = $extval(uint, "CS_HREDRAW")
macdef CS_OWNDC = $extval(uint, "CS_OWNDC")
macdef IDC_ARROW = $extval(ptr, "IDC_ARROW")
(* The icon the program carries (icon/anthracite.rc). *)
macdef PROGRAM_ICON = $extval(ptr, "MAKEINTRESOURCEW(1)")

fun GetModuleHandleW(name: ptr(null)):<!ref> ptr = "mac#"
fun LoadCursorW(module: ptr(null), name: ptr):<!ref> ptr = "mac#"
(* NULL when the program carries no such icon, as those of the tests; it is shared and never given back. *)
fun LoadIconW(module: ptr, name: ptr):<!ref> ptr = "mac#"
fun RegisterClassExW(class: &WindowClass):<!ref,!wrt> usint = "mac#"
fun UnregisterClassW(name: ptr, module: ptr):<!ref,!wrt> int = "mac#"

(* What Windows does with a message when the window has no wish of its own. *)
fun DefWindowProcW{l:agez}{m:nat}{p:addr}(
    rest: !option_v(AtRest(l), l > null), held: !MessageHolds(m, p) | window: ptr,
    message: uint(m),
    w: ullint,
    l: ullint
):<1> llint = "mac#"

(* The cell tied to the window under a name (units of UTF-16 with a 0 behind them); null when none is. It is lent to the
   window function until it returns. *)
fun GetPropW{n:pos}(window: ptr, name: &(@[usint][n])):<!ref> [l:agez] (
    option_v(AtRest(l), l > null), option_v(AtRest(l), l > null) -<lin,prf> void | ptr(l)
) = "mac#"
fun SetPropW{n:pos}{l:agz}(
    tied: !unit_v >> option_v(CellTied(l), r != 0) | window: ptr,
    name: &(@[usint][n]),
    cell: ptr(l)
):<!ref,!wrt> #[r:int] int(r) = "mac#"
fun RemovePropW{n:pos}{l:agz}(
    tied: CellTied(l) | window: ptr,
    name: &(@[usint][n])
):<!ref,!wrt> ptr = "mac#"

(* ---- The window ---- *)

stacst per_monitor:addr

macdef DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 =
    $extval(ptr(per_monitor), "DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2")
macdef WS_OVERLAPPEDWINDOW = $extval(uint, "WS_OVERLAPPEDWINDOW")
macdef CW_USEDEFAULT = $extval(int, "CW_USEDEFAULT")
macdef SW_SHOWDEFAULT = $extval(int, "SW_SHOWDEFAULT")
macdef SWP_NOMOVE = $extval(uint, "SWP_NOMOVE")
macdef SWP_NOZORDER = $extval(uint, "SWP_NOZORDER")
macdef SWP_NOACTIVATE = $extval(uint, "SWP_NOACTIVATE")

(* Before the first window: its pixels are those of the screen. *)
fun SetProcessDpiAwarenessContext(context: ptr(per_monitor)):<!ref,!wrt> int = "mac#"
(* No cell is tied to the window while it is made, nor when it ends. *)
fun CreateWindowExW(
    extended: uint,
    class: ptr,
    title: ptr,
    style: uint,
    x: int,
    y: int,
    w: int,
    h: int,
    parent: ptr(null),
    menu: ptr(null),
    module: ptr,
    told: ptr(null)
):<1> ptr = "mac#"
fun DestroyWindow(window: ptr):<1> int = "mac#"
fun ShowWindow{l:agz}(rest: !AtRest(l) | window: ptr, how: int):<1> int = "mac#"
fun SetWindowPos{l:agez}(
    rest: !option_v(AtRest(l), l > null) | window: ptr,
    after: ptr(null),
    x: int,
    y: int,
    w: int,
    h: int,
    flags: uint
):<1> int = "mac#"
fun GetDpiForWindow(window: ptr):<!ref> uint = "mac#"
(* The place of a client area becomes that of a window around it. *)
fun AdjustWindowRectExForDpi(
    place: &Rect >> _,
    style: uint,
    menu: int,
    extended: uint,
    dpi: uint
):<!ref,!wrt> int = "mac#"
fun GetClientRect(window: ptr, area: &Rect >> _):<!ref,!wrt> int = "mac#"
fun ScreenToClient(window: ptr, point: &Point >> _):<!ref,!wrt> int = "mac#"

typedef Painting = $extype_struct "struct tagPAINTSTRUCT" of {
    hdc = ptr
}

fun BeginPaint{l:agz}(rest: !AtRest(l) | window: ptr, painting: &Painting >> _):<1> ptr = "mac#"
(* C takes it for reading only: then its place is given, not a reference. *)
fun EndPaint{l:agz}{m:addr}(
    rest: !AtRest(l), painting: !Painting @ m | window: ptr,
    at: ptr(m)
):<1> int = "mac#"

(* ---- Messages ---- *)

typedef Message = $extype_struct "struct tagMSG" of {
    hwnd = ptr,
    message = uint,
    wParam = ullint
}

macdef PM_REMOVE = $extval(uint, "PM_REMOVE")

(* Not 0: a message was there, and it is taken. *)
fun PeekMessageW{l:agz}(
    rest: !AtRest(l) | message: &Message >> _,
    window: ptr,
    first: uint,
    last: uint,
    how: uint
):<1> int = "mac#"
(* What a key types comes as messages of its own after this. *)
fun TranslateMessage{l:agz}{m:addr}(
    rest: !AtRest(l), message: !Message @ m | at: ptr(m)
):<1> int = "mac#"
fun DispatchMessageW{l:agz}{m:addr}(
    rest: !AtRest(l), message: !Message @ m | at: ptr(m)
):<1> llint = "mac#"

macdef QS_ALLINPUT = $extval(uint, "QS_ALLINPUT")
macdef MWMO_INPUTAVAILABLE = $extval(uint, "MWMO_INPUTAVAILABLE")

(* The first n handles, or a message; INFINITE is the greatest number of milliseconds. *)
fun MsgWaitForMultipleObjectsEx{l:agz}{n:nat | n <= 2}(
    rest: !AtRest(l) | n: uint(n),
    handles: &(@[ptr][2]),
    milliseconds: uint,
    messages: uint,
    how: uint
):<1> uint = "mac#"

(* ---- Keys and the pointer ---- *)

(* Below 0 while the key is down, as it was at the message taken last. *)
fun GetKeyState(key: int):<!ref> sint = "mac#"
fun GetKeyboardLayout(thread: uint):<!ref> ptr = "mac#"
(* The units the key types while the keys marked in down are held; below 0 for a dead key. With the flag 4 what a dead
   key began stays as it is. *)
fun ToUnicodeEx(
    key: uint,
    scan: uint,
    down: &(@[byte][256]),
    units: &(@[usint][8]) >> _,
    room: int(8),
    flags: uint,
    layout: ptr
):<!ref,!wrt> int = "mac#"
fun SetCapture{l:agz}(rest: !AtRest(l) | window: ptr):<1> ptr = "mac#"
fun ReleaseCapture{l:agz}(rest: !AtRest(l) | (**) ):<1> int = "mac#"
