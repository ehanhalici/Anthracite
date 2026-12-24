(* The numbers of win_win32/w32_numbers.sats against the headers of Windows, each by its name. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "win_win32/header_airlock.sats"
staload "win_win32/w32_numbers.sats"

(* One number that is another in the header, named. *)
fn number_wrong(name: string, ours: int, theirs: int): Nat =
    if ours = theirs then
        0
    else let
        val () =
            println!("event=number status=wrong name=", name, " ours=", ours, " header=", theirs)
    in
        1
    end

implement main() = let
    val wrong =
        number_wrong("WM_SIZE", WM_SIZE, HEADER_WM_SIZE)
            + number_wrong("WM_PAINT", WM_PAINT, HEADER_WM_PAINT)
            + number_wrong("WM_CLOSE", WM_CLOSE, HEADER_WM_CLOSE)
            + number_wrong("WM_QUERYENDSESSION", WM_QUERYENDSESSION, HEADER_WM_QUERYENDSESSION)
            + number_wrong("WM_QUIT", WM_QUIT, HEADER_WM_QUIT)
            + number_wrong("WM_ERASEBKGND", WM_ERASEBKGND, HEADER_WM_ERASEBKGND)
            + number_wrong("WM_ENDSESSION", WM_ENDSESSION, HEADER_WM_ENDSESSION)
            + number_wrong("WM_GETMINMAXINFO", WM_GETMINMAXINFO, HEADER_WM_GETMINMAXINFO)
            + number_wrong("WM_KEYDOWN", WM_KEYDOWN, HEADER_WM_KEYDOWN)
            + number_wrong("WM_KEYUP", WM_KEYUP, HEADER_WM_KEYUP)
            + number_wrong("WM_CHAR", WM_CHAR, HEADER_WM_CHAR)
            + number_wrong("WM_DEADCHAR", WM_DEADCHAR, HEADER_WM_DEADCHAR)
            + number_wrong("WM_SYSKEYDOWN", WM_SYSKEYDOWN, HEADER_WM_SYSKEYDOWN)
            + number_wrong("WM_SYSKEYUP", WM_SYSKEYUP, HEADER_WM_SYSKEYUP)
            + number_wrong("WM_SYSCHAR", WM_SYSCHAR, HEADER_WM_SYSCHAR)
            + number_wrong("WM_SYSDEADCHAR", WM_SYSDEADCHAR, HEADER_WM_SYSDEADCHAR)
            + number_wrong("WM_MOUSEMOVE", WM_MOUSEMOVE, HEADER_WM_MOUSEMOVE)
            + number_wrong("WM_LBUTTONDOWN", WM_LBUTTONDOWN, HEADER_WM_LBUTTONDOWN)
            + number_wrong("WM_LBUTTONUP", WM_LBUTTONUP, HEADER_WM_LBUTTONUP)
            + number_wrong("WM_RBUTTONDOWN", WM_RBUTTONDOWN, HEADER_WM_RBUTTONDOWN)
            + number_wrong("WM_RBUTTONUP", WM_RBUTTONUP, HEADER_WM_RBUTTONUP)
            + number_wrong("WM_MBUTTONDOWN", WM_MBUTTONDOWN, HEADER_WM_MBUTTONDOWN)
            + number_wrong("WM_MBUTTONUP", WM_MBUTTONUP, HEADER_WM_MBUTTONUP)
            + number_wrong("WM_MOUSEWHEEL", WM_MOUSEWHEEL, HEADER_WM_MOUSEWHEEL)
            + number_wrong("WM_CAPTURECHANGED", WM_CAPTURECHANGED, HEADER_WM_CAPTURECHANGED)
            + number_wrong("WM_DPICHANGED", WM_DPICHANGED, HEADER_WM_DPICHANGED)
            + number_wrong("WM_DESTROYCLIPBOARD", WM_DESTROYCLIPBOARD, HEADER_WM_DESTROYCLIPBOARD)
            + number_wrong("SIZE_MINIMIZED", SIZE_MINIMIZED, HEADER_SIZE_MINIMIZED)
            + number_wrong("VK_BACK", VK_BACK, HEADER_VK_BACK)
            + number_wrong("VK_TAB", VK_TAB, HEADER_VK_TAB)
            + number_wrong("VK_RETURN", VK_RETURN, HEADER_VK_RETURN)
            + number_wrong("VK_SHIFT", VK_SHIFT, HEADER_VK_SHIFT)
            + number_wrong("VK_CONTROL", VK_CONTROL, HEADER_VK_CONTROL)
            + number_wrong("VK_MENU", VK_MENU, HEADER_VK_MENU)
            + number_wrong("VK_CAPITAL", VK_CAPITAL, HEADER_VK_CAPITAL)
            + number_wrong("VK_ESCAPE", VK_ESCAPE, HEADER_VK_ESCAPE)
            + number_wrong("VK_SPACE", VK_SPACE, HEADER_VK_SPACE)
            + number_wrong("VK_PRIOR", VK_PRIOR, HEADER_VK_PRIOR)
            + number_wrong("VK_NEXT", VK_NEXT, HEADER_VK_NEXT)
            + number_wrong("VK_END", VK_END, HEADER_VK_END)
            + number_wrong("VK_HOME", VK_HOME, HEADER_VK_HOME)
            + number_wrong("VK_LEFT", VK_LEFT, HEADER_VK_LEFT)
            + number_wrong("VK_UP", VK_UP, HEADER_VK_UP)
            + number_wrong("VK_RIGHT", VK_RIGHT, HEADER_VK_RIGHT)
            + number_wrong("VK_DOWN", VK_DOWN, HEADER_VK_DOWN)
            + number_wrong("VK_DELETE", VK_DELETE, HEADER_VK_DELETE)
            + number_wrong("VK_LWIN", VK_LWIN, HEADER_VK_LWIN)
            + number_wrong("VK_RWIN", VK_RWIN, HEADER_VK_RWIN)
            + number_wrong("VK_NUMPAD0", VK_NUMPAD0, HEADER_VK_NUMPAD0)
            + number_wrong("VK_DIVIDE", VK_DIVIDE, HEADER_VK_DIVIDE)
            + number_wrong("VK_F1", VK_F1, HEADER_VK_F1)
            + number_wrong("VK_F4", VK_F4, HEADER_VK_F4)
            + number_wrong("VK_F12", VK_F12, HEADER_VK_F12)
            + number_wrong("VK_NUMLOCK", VK_NUMLOCK, HEADER_VK_NUMLOCK)
            + number_wrong("VK_SCROLL", VK_SCROLL, HEADER_VK_SCROLL)
            + number_wrong("VK_LSHIFT", VK_LSHIFT, HEADER_VK_LSHIFT)
            + number_wrong("VK_LCONTROL", VK_LCONTROL, HEADER_VK_LCONTROL)
            + number_wrong("VK_RCONTROL", VK_RCONTROL, HEADER_VK_RCONTROL)
            + number_wrong("VK_LMENU", VK_LMENU, HEADER_VK_LMENU)
            + number_wrong("VK_RMENU", VK_RMENU, HEADER_VK_RMENU)
            + number_wrong("VK_PROCESSKEY", VK_PROCESSKEY, HEADER_VK_PROCESSKEY)
            + number_wrong("WAIT_OBJECT_0", WAIT_OBJECT_0, HEADER_WAIT_OBJECT_0)
            + number_wrong("WAIT_ABANDONED_0", WAIT_ABANDONED_0, HEADER_WAIT_ABANDONED_0)
            + number_wrong("WAIT_TIMEOUT", WAIT_TIMEOUT, HEADER_WAIT_TIMEOUT)
            + number_wrong("WAIT_FAILED", WAIT_FAILED, HEADER_WAIT_FAILED)
    val () = println!("event=w32_numbers numbers=65 wrong=", wrong)
in
    if wrong > 0 then 1 else 0
end
