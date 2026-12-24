(* The names of files on Windows change here and nowhere else: one file moved, and two that change places.

   Windows has no call that lets two files change places. ReplaceFileW gives a the file that is at b and, before that,
   what is at a a name of its own, old; then the one at old goes to b. What the documentation of ReplaceFileW
   says of its failures:
     ERROR_UNABLE_TO_REMOVE_REPLACED (1175)    both files have the names they had
     ERROR_UNABLE_TO_MOVE_REPLACEMENT (1176)   both files have the names they had, for a name old was given
     ERROR_UNABLE_TO_MOVE_REPLACEMENT_2 (1177) nothing is at a: what was there is at old, b is as it was
     any other                                 both files have the names they had
   The way back does not believe the number: whatever is at old goes back to a, if nothing is at a
   (old_put_back). That is right in all four cases, and in one the documentation does not know. *)
staload "effect/need.sats"
staload "os_win/wide.sats"

datatype MoveRule =
    (* what is at the new name is replaced *)
    | MoveOver
    (* nothing may be there *)
    | MoveToFree

(* The file or folder at from takes the name to, on the same volume, and the disk has it when this returns. One that
   another program holds is asked for again (files_io.sats patience_wait). *)
fun wide_moved(from: !Wide, to: !Wide, rule: MoveRule):<1> Effected
(* Removes the file at path; one that stays is written over by the next save of the same file. *)
fun wide_removed(path: !Wide):<1> void

(* After a ReplaceFileW that failed: what is at old goes back to a. *)
datatype OldEnd =
    (* nothing is at old *)
    | OldIsBack
    (* it could not go back, and is at old *)
    | OldStays

fun old_put_back(old: !Wide, a: !Wide):<1> OldEnd

(* The swap itself. old and spare are two names where nothing is, in the folder of a. *)
datatype SwapEnd =
    | SwapDone
    (* a and b are as they were *)
    | SwapNotDone
    (* a or b is not as it was, and what is missing is at old or at spare *)
    | SwapBroken

fun wide_swapped(a: !Wide, b: !Wide, old: !Wide, spare: !Wide):<1> SwapEnd
(* The second half: the new file is at a, the one it replaced at old, nothing at b. *)
fun swap_finished(a: !Wide, b: !Wide, old: !Wide, spare: !Wide):<1> SwapEnd
