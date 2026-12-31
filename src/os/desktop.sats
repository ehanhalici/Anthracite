(* What the desktop around the program offers. *)
staload "mem.sats"

(* Opens a link with the program the user chose for it; nothing tells whether one came up. *)
fun open_link(url: string):<1> void
(* The file of an installed monospace face, and of a face with the Arabic letters, as a C string in
   dst: whether there is one. *)
fun mono_font_file{c,n:nat | n <= c}(dst: !BufN(c), n: int(n)):<1> bool
fun arabic_font_file{c,n:nat | n <= c}(dst: !BufN(c), n: int(n)):<1> bool

(* ---- The folder of the notes ---- *)

(* The folder a system gives this program alone for what a person writes, where it gives one. *)
fun own_notes_folder():<!ref> Stropt0
(* Whether the system has a window of its own to choose a folder with: where it has none its path is typed. *)
fun has_folder_dialog():<> bool
(* Opens that window, or, for the path of a folder, has the user let the program into it. The folder that is open to the
   program then comes as an event of the window (win/input.sats KindFolder), and nothing when the user chose none. *)
fun folder_ask(folder: string):<1> void
(* Whether the system keeps the program out of the folder until the user lets it in. *)
fun folder_is_refused(folder: string):<1> bool
