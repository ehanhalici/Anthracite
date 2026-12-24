(* The names the backend gives files of its own: the one a save writes before it takes the name of the one it
   replaces, the one that keeps what a swap takes away, and the unsaved copies. Pure: no call is made. *)
staload "mem.sats"

(* What a file beside another is for. *)
datatype BesideFor =
    (* the new bytes of a save *)
    | BesideNew
    (* what the file held before a swap *)
    | BesideOld

typedef BesideNumber = natLt(1000)

(* The path of a file of that use in the folder of the one at path, as a C string: ".anthracite-new-<hash>.tmp"
   or ".anthracite-old-<hash>.tmp", with "-<number>" before the end for a number above 0. The hash is of the
   file's name, so its length does not matter, and a name that starts with a '.' is no change to tell of
   (os/change_watch.sats). A path that ends in '/', "." or ".." names no file and has none: the text is empty. *)
fun path_beside(path: string, use: BesideFor, number: BesideNumber):<1> Buf

(* The name of the unsaved copy of the note at path, as bytes: "<hash>_<name>", the hash of the whole path in
   sixteen hexadecimal digits (64-bit FNV-1a, whose arithmetic is modulo 2^64), then the bytes behind the last
   '/' of the path, at most COPY_NAME_BYTES of them and whole characters. Another path has another hash; and
   what the name says is a name on Windows whatever the path is, with ".base" behind it too. *)
macdef COPY_NAME_BYTES = 200

fun copy_name(path: string):<1> Buf
