(* The name the backend gives the unsaved copy of a note. Pure: no call is made. *)
staload "mem.sats"

(* The name of the unsaved copy of the note at path, as bytes: "<hash>_<name>", the hash of the whole path in
   sixteen hexadecimal digits (64-bit FNV-1a, whose arithmetic is modulo 2^64), then the bytes behind the last
   '/' of the path, at most COPY_NAME_BYTES of them and whole characters. Another path has another hash; and
   what the name says is a name on Windows whatever the path is, with ".base" behind it too. *)
macdef COPY_NAME_BYTES = 200

fun copy_name(path: string):<1> Buf
