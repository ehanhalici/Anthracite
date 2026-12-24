(* The operating system in memory, for the tests: os/files.sats and os/change_watch.sats over a tree of
   its own, in ATS alone. Its clock is the count of the changes, so the same run always has the same
   answers. The runner of a test starts it, says which call fails or what another program does before or
   after which call, and looks at what is left. A program is built over it by the order of the include
   directories (cmake/InfrastructureTests.cmake,
   anthracite_memory_compile). *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "os/changes.sats"
staload "os_memory/memory_tree.sats"
staload "os_memory/memory_act.sats"

(* The calls of the two faces, by what they ask. AnyCall stands for all of them, in a plan alone. *)
datatype MemoryCall =
    | AnyCall
    (* the readers of whole files and of their first bytes *)
    | CallRead
    | CallStamp
    (* path_exists, path_is_dir, path_is_link, file_size *)
    | CallAsk
    (* write_file, fs_write_buf, create_empty_file *)
    | CallWrite
    | CallMakeDir
    | CallRename
    | CallRenameNew
    | CallSwap
    (* by a path or in an open directory *)
    | CallUnlink
    | CallRemoveDir
    | CallCopy
    (* birth_time, kept_birth_time *)
    | CallTimes
    | CallKeep
    | CallOpenDir
    | CallNextEntry
    | CallWatch
    | CallPoll

(* What goes wrong. A call that fails changes nothing, as the faces say: of a write that breaks off half
   way nothing is to be seen. *)
datatype MemoryFault =
    (* the disk is full *)
    | FaultNoRoom
    (* no right to it: a file that may not be opened is told as one that is missing *)
    | FaultNoRight
    (* it broke off half way *)
    | FaultCutShort

(* ---- The runner ----------------------------------------------------------------- *)

(* An empty system: the root directory, nothing planned, no call made. What was there is gone. *)
fun memory_start():<1> void
(* The program begins anew over the files that are there: its plans and open directories are gone. *)
fun memory_begins_anew():<1> void

(* What the file system cannot do: every such call fails, from now until memory_start. *)
datatype MemoryLack =
    | LacksNothing
    (* swap_paths *)
    | LacksSwap
    (* nor rename_new *)
    | LacksNewNames

fun memory_lacks(lack: MemoryLack):<1> void

(* From now on, the nth call of that kind fails. *)
fun memory_fails(call: MemoryCall, nth: Sz, why: MemoryFault):<1> void
(* The program ends just before that call: neither it nor any later one takes effect. *)
fun memory_ends(call: MemoryCall, nth: Sz):<1> void
(* Another program acts just before or just after that call. *)
fun memory_before(call: MemoryCall, nth: Sz, a: MemoryAct):<1> void
fun memory_after(call: MemoryCall, nth: Sz, a: MemoryAct):<1> void
(* Another program acts now: whether it took effect. *)
fun memory_other(a: MemoryAct):<1> bool

(* The calls made since the start, the plans not met yet, the changes made, the directories open. *)
fun memory_calls():<1> Sz
(* What the call of that number was, "none" when it was not made. *)
fun memory_call_name(number: Sz):<1> string
fun memory_planned():<1> Sz
fun memory_changes():<1> Sz
fun memory_open_dirs():<1> Sz
(* The bytes of the file at a path, read past the plan: no call is made. *)
fun memory_bytes(path: string):<1> Option_vt(Buf)
(* The names in the directory at a path, read so too. *)
fun memory_names(path: string):<1> [n:nat] Names(n)

(* ---- The faces ------------------------------------------------------------------ *)

datatype CallAnswer =
    | CallGoes
    | CallFails
    (* FaultNoRight *)
    | CallNotAllowed

(* Every call of the faces starts and ends with these two. *)
fun call_begins(call: MemoryCall):<1> CallAnswer
fun call_ends():<1> void

viewdef Lent(a:vt@ype,l:addr) = (a @ l, a @ l -<lin,prf> void)

fun tree_lent():<1> [l:addr] (Lent(Tree, l) | ptr(l))
fun journal_lent():<1> [l:addr] (Lent(Journal, l) | ptr(l))

(* The open directories: the number of each, the entry it is, the names not told yet. *)
datavtype Handles(int) =
    | HandlesNil(0) of ()
    | {n:nat}{k:nat} HandlesCons(n + 1) of (Sz, NodeId, Names(k), Handles(n))

vtypedef OpenDirs = [n:nat] Handles(n)

fun handles_lent():<1> [l:addr] (Lent(OpenDirs, l) | ptr(l))
