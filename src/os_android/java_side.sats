(* The way between the program and its Java side, in one process: a socket for texts, both ways, beside those of the
   window (win_android/android_link.sats). The environment names each by its number. *)
staload "mem.sats"
staload "os_posix/descriptor.sats"

(* ---- Descriptors ---- *)

(* The number the variable has, ~1 when it has none. *)
fun descriptor_named(name: string):<!ref> FdRead

datavtype Copied =
    | {d:nat} CopiedAs of (FdHeld(d) | int(d))
    | CopiedNone of ()

fun descriptor_copy{d:int}(fd: int(d)):<!wrt> Copied
fun descriptor_closed{d:nat}(pf: FdHeld(d) | fd: int(d)):<!wrt> void

(* ---- What the program asks of Java ---- *)

datatype JavaAsk =
    (* opens the address the text is with the app the user chose for it *)
    | AskLink
    (* lets the user choose a folder, or, when the text is one, lets the program into it: the answer comes as an event of
       the window (KindFolder) *)
    | AskFolder
    (* shows the keyboard what is around the caret: the text begins with numbers (win_android/android_field.dats) *)
    | AskField
    (* the keyboard comes up; no text *)
    | AskKeyboard
    (* the text is the clipboard's from now on *)
    | AskCopy
    (* brings the text of the clipboard, as an event of the window; no text *)
    | AskPaste
    (* the app goes behind the others; no text *)
    | AskBehind

(* Java does it on its own thread; that it is gone is seen elsewhere. *)
fun java_ask(what: JavaAsk, text: !Buf):<1> void

(* ---- What Java brings ---- *)

(* The most bytes of one text. *)
stadef BROUGHT_MAX = 16777216

macdef BROUGHT_MAX = 16777216

(* The text of n bytes that belongs to a message of Java: it is on its way, and this waits for the rest of it. None when
   Java is gone. *)
fun java_brought{n:nat | n <= BROUGHT_MAX}(n: int(n)):<1> Option_vt(Buf)
