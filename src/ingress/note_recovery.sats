(* The files a save leaves beside a note when it does not come to its end (os/beside_names.sats): the program
   ended, or a call failed. One may hold the only copy of a text another program wrote, so none is written over
   and none is removed before its bytes are known to be somewhere else. What is nowhere else becomes a note the
   user sees, in the same folder:
     "<note> (kurtarılan).md", "<note> (kurtarılan 2).md", ...
   and "kurtarılan not.md", "kurtarılan not 2.md", ... for a file whose name does not say whose it is (the
   ".anthracite.tmp" of earlier versions). *)
staload "mem.sats"
staload "effect/need.sats"
staload "os/beside_names.sats"
staload "ingress/ingress.sats"

(* What became of such a file. *)
datavtype Settled =
    (* its bytes are elsewhere too, or it had none to keep: it is gone *)
    | SettledNothing of ()
    (* the note it is now: its path, a C string *)
    | SettledAs of (Buf)
    (* on a disk it is only here, and the note's unsaved copy has it too: it is where it was, and the user
       sees its text when the note is opened. Once the note is saved with it, it is elsewhere *)
    | SettledWaits of ()
    (* it got no other name and is where it was; that is logged *)
    | SettledStays of ()

(* The file at place, left beside the note at note. New bytes on their way are removed: the note is whole.
   One that holds what the note, the base of its unsaved copy or a note recovered before holds is removed.
   The unsaved copy itself is no reason to remove it: that may be in memory and end with the system
   (SettledWaits). What a swap took away gets the note's own name back when nothing has it. *)
fun beside_settled(pf: !Ingress | place: string, note: string, use: BesideFor): Settled

(* The paths of the notes that were made of such files, as C strings. *)
datavtype Recovered(int) =
    | RecoveredNil(0) of ()
    | {n:nat} RecoveredCons(n + 1) of (Buf, Recovered(n))

vtypedef RecoveredNotes = [n:nat] Recovered(n)

fun recovered_free{n:nat}(xs: Recovered(n)): void

(* Every such file in the vault, asked for when the vault is opened and before its notes are. Folders whose
   name starts with a '.' are left out and symbolic links are not followed, as in the tree and the search; a
   folder that could not be listed to its end is logged. *)
fun ingress_recover_notes(pf: !Ingress | vault: !Buf): RecoveredNotes

(* ---- For the save itself (ingress_need.dats) ---------------------------------------------- *)

(* The base of a note's unsaved edits lives beside its unsaved copy: from the path of the copy (it is
   consumed) that of the base; none for a copy without a path. *)
fun base_beside(copy: Buf): Buf

(* The file at path (a C string) is removed when it is there; a failed removal is reported. *)
fun forget_copy(path: string): void

(* How a file got a path. *)
datavtype NameTaken =
    | NameMoved of ()
    (* the bytes are a new file there, and the first one is gone *)
    | NameCopied of ()
    | NameNot of IngressError

(* The file at place gets the path to when nothing is there: what another program makes there first stays, and
   place then too. Where the file system has no step for that (os/files.sats rename_new) the bytes go into a new
   file, which every system makes only when there is none. A program that ends meanwhile leaves half of them there
   and all of them at place. *)
fun name_taken(place: string, to: string): NameTaken

(* What the file at path holds against the bytes it is to hold. *)
datatype FileHolds =
    | HoldsThem
    (* other bytes, or bytes that cannot be read *)
    | HoldsOthers
    | HoldsNone

fun file_holds(pf: !Ingress | path: string, bytes: !Buf): FileHolds

(* Nothing is at path. It takes more than one answer: path_exists also says no when the system did not tell,
   and a file that may not be opened is told as missing. *)
fun is_free(pf: !Ingress | path: string): bool
