(* The numbers Windows has for its messages, keys and formats, by the names of its headers (winuser.h). They are fixed by
   Windows, so what is decided about them needs none of its headers and is asked on every system;
   tests/win_win32/w32_numbers_contracts.dats holds each against the header. *)
(* Messages. *)
macdef WM_SIZE = 0x0005
macdef WM_PAINT = 0x000F
macdef WM_CLOSE = 0x0010
macdef WM_QUERYENDSESSION = 0x0011
macdef WM_QUIT = 0x0012
macdef WM_ERASEBKGND = 0x0014
macdef WM_ENDSESSION = 0x0016
macdef WM_GETMINMAXINFO = 0x0024
macdef WM_KEYDOWN = 0x0100
macdef WM_KEYUP = 0x0101
macdef WM_CHAR = 0x0102
macdef WM_DEADCHAR = 0x0103
macdef WM_SYSKEYDOWN = 0x0104
macdef WM_SYSKEYUP = 0x0105
macdef WM_SYSCHAR = 0x0106
macdef WM_SYSDEADCHAR = 0x0107
macdef WM_MOUSEMOVE = 0x0200
macdef WM_LBUTTONDOWN = 0x0201
macdef WM_LBUTTONUP = 0x0202
macdef WM_RBUTTONDOWN = 0x0204
macdef WM_RBUTTONUP = 0x0205
macdef WM_MBUTTONDOWN = 0x0207
macdef WM_MBUTTONUP = 0x0208
macdef WM_MOUSEWHEEL = 0x020A
macdef WM_CAPTURECHANGED = 0x0215
macdef WM_DPICHANGED = 0x02E0
macdef WM_DESTROYCLIPBOARD = 0x0307

(* What WM_SIZE says of a window that shows nothing. *)
macdef SIZE_MINIMIZED = 1

(* Keys. The digits and the letters A to Z have the numbers of their capital characters. *)
macdef VK_BACK = 0x08
macdef VK_TAB = 0x09
macdef VK_RETURN = 0x0D
macdef VK_SHIFT = 0x10
macdef VK_CONTROL = 0x11
macdef VK_MENU = 0x12
macdef VK_CAPITAL = 0x14
macdef VK_ESCAPE = 0x1B
macdef VK_SPACE = 0x20
macdef VK_PRIOR = 0x21
macdef VK_NEXT = 0x22
macdef VK_END = 0x23
macdef VK_HOME = 0x24
macdef VK_LEFT = 0x25
macdef VK_UP = 0x26
macdef VK_RIGHT = 0x27
macdef VK_DOWN = 0x28
macdef VK_DELETE = 0x2E
macdef VK_LWIN = 0x5B
macdef VK_RWIN = 0x5C
macdef VK_NUMPAD0 = 0x60
macdef VK_DIVIDE = 0x6F
macdef VK_F1 = 0x70
macdef VK_F4 = 0x73
macdef VK_F12 = 0x7B
macdef VK_NUMLOCK = 0x90
macdef VK_SCROLL = 0x91
macdef VK_LSHIFT = 0xA0
macdef VK_LCONTROL = 0xA2
macdef VK_RCONTROL = 0xA3
macdef VK_LMENU = 0xA4
macdef VK_RMENU = 0xA5
macdef VK_PROCESSKEY = 0xE5

(* What a wait for several things answers (winbase.h), WAIT_FAILED read as an int. *)
macdef WAIT_OBJECT_0 = 0
macdef WAIT_ABANDONED_0 = 0x80
macdef WAIT_TIMEOUT = 258
macdef WAIT_FAILED = ~1
