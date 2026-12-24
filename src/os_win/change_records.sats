(* What Windows writes of the changes below a directory (FILE_NOTIFY_INFORMATION), read into the paths the
   program is told (os/change_watch.sats). Pure: no call is made. *)
staload "foundation/arith.sats"
staload "mem.sats"

datatype ChangeKind =
    | ChangeCame
    | ChangeWent
    (* its bytes or its times; of a directory: that an entry came or went, which is told by itself *)
    | ChangeWritten
    | ChangeNamedAway
    | ChangeNamedHere

(* The most changes of one poll. *)
stadef CHANGES_MAX = 1000000

macdef CHANGES_MAX = 1000000

(* The changes, the last one first: each with its path from the watched directory on, '/' between its parts, a C string;
   the empty path is that directory. *)
datavtype Told(int) =
    | ToldNil(0) of ()
    | {n:nat} ToldCons(n + 1) of (Buf, ChangeKind, Told(n))

(* Whether everything the records say is told: something that is not may have changed anything. *)
datatype TellWhole =
    | TellsAll
    | TellsSome

vtypedef Telling = [n:nat | n <= CHANGES_MAX] @{
    changes = Told(n),
    count = int(n),
    whole = TellWhole
}

fun told_free{n:nat}(changes: Told(n)):<!ntm,!ref,!wrt> void

(* The first t bytes at the array are records: their changes behind those told already.
   A path with a part that starts with a '.' is left out. One whose part looks like the short name Windows gives a long
   one (NOTLAR~1.MD) is told by the directory that part is in, for no other path of the program is spelled so.
   Of one path in a row: a write is no change of its own beside any other, and what came where something went is one change.
   So a file that is replaced is told once, and each name of a rename once. *)
fun records_told{m,t:nat | t <= m; m <= SZ_MAX}(
    bytes: &(@[byte][m]),
    t: int(t),
    telling: &Telling >> _
):<1> void
