(* The paths of the program and those of Windows. The program writes '/' between the parts and nothing else: a
   path that Windows would read in another way than it is written (a '\' parts it too, "note.md:x" is a stream
   beside the note, "CON" is a device, "note." is "note") names nothing here and is refused before a call sees
   it. Pure: no call is made. *)
staload "mem.sats"

(* Whether path may be asked of Windows: X:/..., //server/share/..., or one from the working directory. Every
   part has to be a name (name_is_sound), "." and ".." aside, which mean what they always do. *)
fun path_is_sound(path: !Buf):<> bool
(* Whether name is that of one entry of a directory: 1 to 255 bytes, none of them below ' ' nor one of
   " * : < > ? / \ |, neither ' ' nor '.' at its end, and no device, whatever extension follows (CON, PRN, AUX,
   NUL, COM1 to COM9, LPT1 to LPT9, CONIN$, CONOUT$). *)
fun name_is_sound(name: !Buf):<> bool

(* Whether a sound path says where it starts by itself: it has a drive and its root, or a server and a share. *)
fun path_is_whole(path: !Buf):<> bool
(* The same path with a '\' where a '/' is; a drive alone (X:) is its root. *)
fun path_spelled(path: !Buf):<1> Buf
(* The bytes of path with a '/' where a '\' is, in place: what Windows answers as the program writes it. *)
fun path_from_system(path: !Buf):<!wrt> void

(* As many units make a path too long for a call that reads it as it is (a directory's name has to leave room for
   the name of an entry). *)
macdef PATH_UNITS_LONG = 248

(* full, a whole path as GetFullPathNameW answers it, in the form that has no such limit. *)
fun path_without_limit(full: !Buf):<1> Buf
