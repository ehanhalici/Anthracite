(* What the desktop around the program offers. *)
staload "mem.sats"

(* Opens a link with the program the user chose for it; nothing tells whether one came up. *)
fun open_link(url: string):<!wrt> void
(* The file of an installed monospace face, and of a face with the Arabic letters, as a C string in
   dst: whether there is one. *)
fun mono_font_file{c,n:nat | n <= c}(dst: !BufN(c), n: int(n)):<1> bool
fun arabic_font_file{c,n:nat | n <= c}(dst: !BufN(c), n: int(n)):<1> bool
