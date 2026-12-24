(* The key symbols the program knows by name, with the numbers of X11's keysymdef.h: the protocol fixes
   them, so they need no header of X11. *)
#ifndef ANTHRACITE_WIN_SYMBOL_NUMBERS_HATS
#define ANTHRACITE_WIN_SYMBOL_NUMBERS_HATS

macdef XK_BackSpace = 0xFF08
macdef XK_Tab = 0xFF09
macdef XK_Return = 0xFF0D
macdef XK_Escape = 0xFF1B
macdef XK_Home = 0xFF50
macdef XK_Left = 0xFF51
macdef XK_Up = 0xFF52
macdef XK_Right = 0xFF53
macdef XK_Down = 0xFF54
macdef XK_Page_Up = 0xFF55
macdef XK_Page_Down = 0xFF56
macdef XK_End = 0xFF57
macdef XK_Mode_switch = 0xFF7E
macdef XK_Num_Lock = 0xFF7F
macdef XK_KP_Space = 0xFF80
macdef XK_KP_Tab = 0xFF89
macdef XK_KP_Enter = 0xFF8D
macdef XK_KP_Home = 0xFF95
macdef XK_KP_Left = 0xFF96
macdef XK_KP_Up = 0xFF97
macdef XK_KP_Right = 0xFF98
macdef XK_KP_Down = 0xFF99
macdef XK_KP_Page_Up = 0xFF9A
macdef XK_KP_Page_Down = 0xFF9B
macdef XK_KP_End = 0xFF9C
macdef XK_KP_Delete = 0xFF9F
macdef XK_KP_Equal = 0xFFBD
(* F1 to F12 follow one another. *)
macdef XK_F1 = 0xFFBE
macdef XK_F12 = 0xFFC9
macdef XK_Shift_L = 0xFFE1
macdef XK_Hyper_R = 0xFFEE
macdef XK_Delete = 0xFFFF
macdef XK_ISO_Lock = 0xFE01
macdef XK_ISO_Last_Group_Lock = 0xFE0F
macdef XK_ISO_Left_Tab = 0xFE20
(* A symbol numbered as its character: that number above this one. *)
macdef XK_UNICODE = 0x1000000

#endif
