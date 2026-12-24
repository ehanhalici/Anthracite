(* The names of the files the program puts beside a file of the user's while it saves: the one with the new bytes,
   and the one that keeps what a file held. Plain words: nothing is asked of the system here.

   Such a file is ".anthracite-<use>-<hash>-<number>-<name>.tmp" in the folder of the file it stands beside: the hash
   of that file's name in sixteen hexadecimal digits (64-bit FNV-1a, whose arithmetic is modulo 2^64), the number in
   three, and the name, at most BESIDE_NAME_BYTES of it and whole characters. So it is a name on every system
   (at most 255 bytes) however long the user's is, two files share none, it says whose it is, and it starts with a '.',
   which the tree, the search and the watcher (os/change_watch.sats) pass over. *)
staload "foundation/arith.sats"
staload "mem.sats"

(* What a file beside another is for. *)
datatype BesideFor =
    (* the new bytes on their way: the file they are for is whole, these may be half a text *)
    | BesideNew
    (* the new text of a note, whole, and what the note held once the two have changed places: another program's
       text may be here and nowhere else *)
    | BesideStaged
    (* what the file held, taken away by a swap: it may be nowhere else *)
    | BesideOld

typedef BesideNumber = natLt(1000)

macdef BESIDE_NAME_BYTES = 200

(* The path of a file of that use beside the one at path, as a C string. A path that ends in '/', "." or ".." names
   no file and has none: the text is empty. *)
fun path_beside(path: string, use: BesideFor, number: BesideNumber):<1> Buf

(* Whether the name of a file in a folder is one path_beside gives: its use, and the name of the file it stands
   beside as a C string, cut as said above. *)
datavtype BesideRead =
    | BesideIs of (BesideFor, Buf)
    | BesideIsNot of ()

fun beside_read(name: !Buf):<1> BesideRead

(* ---- For the other names a backend makes ------------------------------------------------------ *)

(* Where the last part of the path in b starts: behind the last '/'. *)
fun last_part{n:nat | n <= SZ_MAX}(b: !BufN(n)):<> [r:nat | r <= n] int(r)

(* The end t moved back to the start of a character that would be cut there. *)
fun character_start{n:nat | n <= SZ_MAX}{f,t:nat | f <= t; t < n}(
    b: !BufN(n),
    f: int(f),
    t: int(t)
):<> [r:nat | f <= r; r <= t] int(r)

(* The hash of the bytes from f to t, its sixteen digits. *)
fun push_hash{n:nat | n <= SZ_MAX}{f,t:nat | f <= t; t <= n}(
    made: &Buf >> _,
    b: !BufN(n),
    f: int(f),
    t: int(t)
):<1> void
