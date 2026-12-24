(* The replacement of a note (src/ingress, NeedReplace) and the recovery of what it left (note_recovery.sats)
   over the system in memory: every call they make fails once, or is the last one before the program ends,
   while another program writes, replaces or removes the note before any of the calls; and all that on file
   systems that cannot let two files change places, or take a name only when it is free. In every order:
     - the note is whole: what it held, the new text or what the other program wrote, and it is there unless
       the other program removed it (where files do not change places: at the latest once the vault is
       opened again);
     - what the other program wrote is still there, in the note or beside it, and it is there still when the
       program, begun anew or not, saves the note once more;
     - done means that the note does not hold the old text any more, any other answer that it does not hold
       the new one; that both are kept means that the new one is in the note and theirs in the one told;
     - nothing stays beside the note when no call failed;
     - once the vault is opened again and no call fails, no file is hidden beside the note and what the other
       program wrote is in a note the user sees, whatever went wrong before, in the recovery too.
   One order is known not to keep this (Hole): any other that breaks a rule is an error, and so is a hole that
   no order finds any more. The plain write (WriteNotePhysical), which compares nothing, is asked for the
   first and the last rule but one. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ingress/note_recovery.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os_memory/memory_tree.sats"
staload "os_memory/memory_act.sats"
staload "os_memory/memory_os.sats"

dynload "os_memory/memory_os.dats"

macdef FOLDER = "/kasa"
macdef NOTE = "/kasa/not.md"
macdef BESIDE = "/kasa/komşu.md"
(* the first name of a note recovered beside it *)
macdef RECOVERED = "/kasa/not (kurtarılan).md"

macdef OLD = "eski\n"
macdef MINE = "benim yazdığım\n"
macdef THEIRS = "onların yazdığı\n"

macdef NEWER = "daha sonra\n"
(* where the other program puts away what has a name it takes: it writes over nothing *)
macdef PUT_AWAY = "/kasa/ayrılan.md"
macdef LATER = "kurtarma sürerken\n"

(* No replacement makes so many calls (checked). *)
#define CALLS_MAX 64

(* ---- One run -------------------------------------------------------------------------- *)

(* What the other program does to the note. *)
datatype Other =
    | OtherNothing
    (* into the file that is there *)
    | OtherWrites
    (* its own file over it *)
    | OtherPuts
    | OtherRemoves

datatype Trouble =
    | TroubleNone
    (* this call fails *)
    | TroubleFails
    (* the program ends before this call *)
    | TroubleEnds

(* Whether the note was there when it was read. *)
datatype NoteStart =
    | NoteThere
    | NoteNot

(* The other program acts before the call other_at, the trouble is at the call trouble_at. *)
typedef Run = @{
    lack = MemoryLack,
    start = NoteStart,
    other = Other,
    other_at = Sz,
    trouble = Trouble,
    trouble_at = Sz
}

datatype Ended =
    | EndedDone
    (* theirs is at the path told, or the old text when it could not be read to be compared; or neither is *)
    | EndedBoth
    | EndedBothLost
    | EndedForeign
    | EndedGone
    | EndedFailed

datatype Holds =
    | HoldsNothing
    | HoldsOld
    | HoldsMine
    | HoldsTheirs
    (* the text of the save after it *)
    | HoldsNewer
    (* what another program wrote while the vault was opened *)
    | HoldsLater
    | HoldsBroken

fun is_text(b: !Buf, text: string): bool = let
    val wanted = need_path(text)
    val n = buf_len(wanted)
    val same = buf_len(b) = n andalso buf_range_eq(b, 0, wanted, 0, n)
    val () = buf_free(wanted)
in
    same
end

fun holds_at(path: string): Holds =
    case+ memory_bytes(path) of
    | ~None_vt() => HoldsNothing()
    | ~Some_vt(b) => let
            val h = (
                if is_text(b, OLD) then
                    HoldsOld()
                else if is_text(b, MINE) then
                    HoldsMine()
                else if is_text(b, THEIRS) then
                    HoldsTheirs()
                else if is_text(b, NEWER) then
                    HoldsNewer()
                else if is_text(b, LATER) then
                    HoldsLater()
                else
                    HoldsBroken()
            ): Holds
            val () = buf_free(b)
        in
            h
        end

(* The folder with another note in it, and the note itself, which keeps a creation time: whether all is there. *)
fun system_made(lack: MemoryLack, start: NoteStart): bool = let
    val () = memory_start()
    val () = memory_lacks(lack)
    val folder = memory_other(ActMakesDir(need_path(FOLDER)))
    val beside = memory_other(ActPuts(need_path(BESIDE), need_path(OLD)))
    val note = (
        case+ start of
        | NoteThere() =>
            if memory_other(ActPuts(need_path(NOTE), need_path(OLD))) then
                memory_other(ActKeeps(need_path(NOTE), 77LL, 7))
            else
                false
        | NoteNot() => true
    ): bool
in
    folder andalso beside andalso note
end

fun run_planned(run: Run): void = let
    val () = (
        case+ run.other of
        | OtherNothing() => ()
        | OtherWrites() =>
            memory_before(AnyCall(), run.other_at, ActWrites(need_path(NOTE), need_path(THEIRS)))
        | OtherPuts() =>
            memory_before(AnyCall(), run.other_at, ActPuts(need_path(NOTE), need_path(THEIRS)))
        | OtherRemoves() => memory_before(AnyCall(), run.other_at, ActUnlinks(need_path(NOTE)))
    ): void
in
    case+ run.trouble of
    | TroubleNone() => ()
    | TroubleFails() => memory_fails(AnyCall(), run.trouble_at, FaultNoRoom())
    | TroubleEnds() => memory_ends(AnyCall(), run.trouble_at)
end

fun replaced(pf: !Ingress | was: NoteWas, text: string): Ended = let
    val answer = ingress_answer(pf | NeedReplace(need_path(NOTE), was, need_path(text)))
in
    case+ answer_replaced(answer) of
    | ~NoteReplaceDone(_, _) => EndedDone()
    | ~NoteReplaceBoth(_, _, kept) => let
            val told = (
                case+ holds_at(buf_cstr(kept)) of
                | HoldsTheirs() => EndedBoth()
                | HoldsNothing() => EndedBothLost()
                | HoldsOld() => EndedBoth()
                | HoldsMine() => EndedBothLost()
                | HoldsNewer() => EndedBothLost()
                | HoldsLater() => EndedBothLost()
                | HoldsBroken() => EndedBothLost()
            ): Ended
            val () = buf_free(kept)
        in
            told
        end
    | ~NoteReplaceForeign() => EndedForeign()
    | ~NoteReplaceGone() => EndedGone()
    | ~NoteReplaceFailed(_) => EndedFailed()
end

(* ---- What a run has to leave ------------------------------------------------------------ *)

fun is_removal(other: Other): bool =
    case+ other of
    | OtherRemoves() => true
    | OtherNothing() => false
    | OtherWrites() => false
    | OtherPuts() => false

fun is_writing(other: Other): bool =
    case+ other of
    | OtherWrites() => true
    | OtherPuts() => true
    | OtherNothing() => false
    | OtherRemoves() => false

fun is_new(start: NoteStart): bool =
    case+ start of
    | NoteNot() => true
    | NoteThere() => false

fun is_calm(trouble: Trouble): bool =
    case+ trouble of
    | TroubleNone() => true
    | TroubleFails() => false
    | TroubleEnds() => false

fun is_failing(trouble: Trouble): bool =
    case+ trouble of
    | TroubleFails() => true
    | TroubleNone() => false
    | TroubleEnds() => false

fun is_ending(trouble: Trouble): bool =
    case+ trouble of
    | TroubleEnds() => true
    | TroubleNone() => false
    | TroubleFails() => false

fun is_done(ended: Ended): bool =
    case+ ended of
    | EndedDone() => true
    | EndedBoth() => false
    | EndedBothLost() => false
    | EndedForeign() => false
    | EndedGone() => false
    | EndedFailed() => false

fun holds_number(h: Holds): Nat =
    case+ h of
    | HoldsNothing() => 0
    | HoldsOld() => 1
    | HoldsMine() => 2
    | HoldsTheirs() => 3
    | HoldsNewer() => 4
    | HoldsLater() => 5
    | HoldsBroken() => 6

fun is_same(a: Holds, b: Holds): bool = holds_number(a) = holds_number(b)

(* What is there after a run: how it ended, what the note holds, whether what the other program wrote is in
   any file of the folder and in one the user sees, and how many files are hidden there. *)
typedef Left = @{
    ended = Ended,
    note = Holds,
    theirs = bool,
    seen = bool,
    hidden = Nat
}

typedef Found = @{
    theirs = bool,
    seen = bool,
    hidden = Nat
}

fun is_theirs(name: !Buf): bool = let
    val path = need_path_in(FOLDER, buf_cstr(name))
    val is = is_same(holds_at(buf_cstr(path)), HoldsTheirs())
    val () = buf_free(path)
in
    is
end

fun names_looked{n:nat} .<n>. (names: Names(n), found: Found): Found =
    case+ names of
    | ~NamesNil() => found
    | ~NamesCons(name, _, rest) => let
            val () = buf_terminate(name)
            val is_hidden = buf_byte_is(name, 0, 46)
            val theirs = is_theirs(name)
            val () = buf_free(name)
        in
            names_looked(
                rest,
                @{
                    theirs = found.theirs orelse theirs,
                    seen = found.seen orelse (theirs andalso not(is_hidden)),
                    hidden = (
                        if is_hidden then
                            found.hidden + 1
                        else
                            found.hidden
                    ): Nat
                }
            )
        end

fun left_now(ended: Ended): Left = let
    val found = names_looked(memory_names(FOLDER), @{theirs = false, seen = false, hidden = 0})
in
    @{
        ended = ended,
        note = holds_at(NOTE),
        theirs = found.theirs,
        seen = found.seen,
        hidden = found.hidden
    }
end

fun is_whole(run: Run, left: Left): bool =
    case+ left.note of
    | HoldsOld() => true
    | HoldsMine() => true
    | HoldsTheirs() => true
    | HoldsNewer() => false
    | HoldsLater() => false
    | HoldsBroken() => false
    | HoldsNothing() => is_removal(run.other) orelse is_new(run.start)

fun can_swap(lack: MemoryLack): bool =
    case+ lack of
    | LacksNothing() => true
    | LacksSwap() => false
    | LacksNewNames() => false

(* A program that ends where files do not change places may leave the note without its name until the vault is
   opened again. *)
fun is_whole_at_once(run: Run, left: Left): bool =
    if is_whole(run, left) then
        true
    else if can_swap(run.lack) then
        false
    else
        is_ending(run.trouble)

fun is_kept(run: Run, left: Left): bool =
    if is_writing(run.other) then
        left.theirs
    else
        true

fun is_seen(run: Run, left: Left): bool = if is_writing(run.other) then left.seen else true

(* The program that ended gave no answer. *)
fun is_told_right(run: Run, left: Left): bool =
    if is_ending(run.trouble) then
        true
    else
        case+ left.ended of
        | EndedDone() => not(is_same(left.note, HoldsOld()))
        | EndedBoth() =>
            if is_same(left.note, HoldsMine()) then
                true
            else if is_removal(run.other) then
                is_same(left.note, HoldsNothing())
            else
                (* written after it *)
                is_writing(run.other) andalso is_same(left.note, HoldsTheirs())
        | EndedBothLost() => false
        | EndedForeign() => not(is_same(left.note, HoldsMine()))
        | EndedGone() => not(is_same(left.note, HoldsMine()))
        | EndedFailed() => not(is_same(left.note, HoldsMine()))

fun is_tidy(run: Run, left: Left): bool =
    if is_calm(run.trouble) then
        left.hidden = 0
    else
        true

(* ---- What is known not to be kept ---------------------------------------------------------- *)

(* The one order in which src/ingress loses their text. *)
datatype Hole =
    (* A file system that has neither a change of places nor a step that takes a free name, and they write
     between the comparison and the rename that takes its place (ingress_need.dats staged_renamed). *)
    | HoleNoNewNames

fun hole_name(hole: Hole): string =
    case+ hole of
    | HoleNoNewNames() => "no_new_names"

(* How many orders fell into the hole, how many into none, and the runs. *)
typedef Tally = @{
    runs = Nat,
    recoveries = Nat,
    longest = Sz,
    unknown = Nat,
    both = Nat,
    no_new_names = Nat
}

fun hole_counted(hole: Hole, tally: &Tally >> _): void =
    case+ hole of
    | HoleNoNewNames() => tally.no_new_names := tally.no_new_names + 1

(* The rules, by what they ask. *)
datatype Rule =
    | RuleWhole
    | RuleKept
    | RuleToldRight
    | RuleTidy
    | RuleOutlivesNextSave
    | RuleSeen
    | RuleNothingHidden
    | RuleTakesNoName

fun rule_name(rule: Rule): string =
    case+ rule of
    | RuleWhole() => "note_is_whole"
    | RuleKept() => "their_text_is_kept"
    | RuleToldRight() => "answer_is_right"
    | RuleTidy() => "nothing_is_left"
    | RuleOutlivesNextSave() => "their_text_outlives_the_next_save"
    | RuleSeen() => "their_text_is_seen_once_opened"
    | RuleNothingHidden() => "nothing_is_hidden_once_opened"
    | RuleTakesNoName() => "a_name_taken_meanwhile_is_left"

fun has_new_names(lack: MemoryLack): bool =
    case+ lack of
    | LacksNothing() => true
    | LacksSwap() => true
    | LacksNewNames() => false

(* Their text lost where no name can be taken safely; every rule after that finds it lost too. *)
fun hole_of(rule: Rule, run: Run): Option_vt(Hole) =
    if has_new_names(run.lack) then
        None_vt()
    else
        case+ rule of
        | RuleKept() => Some_vt(HoleNoNewNames())
        | RuleOutlivesNextSave() => Some_vt(HoleNoNewNames())
        | RuleSeen() => Some_vt(HoleNoNewNames())
        | RuleWhole() => None_vt()
        | RuleToldRight() => None_vt()
        | RuleTidy() => None_vt()
        | RuleNothingHidden() => None_vt()
        | RuleTakesNoName() => None_vt()

(* ---- The report --------------------------------------------------------------------------- *)

fun holds_name(h: Holds): string =
    case+ h of
    | HoldsNothing() => "nothing"
    | HoldsOld() => "old"
    | HoldsMine() => "mine"
    | HoldsTheirs() => "theirs"
    | HoldsNewer() => "newer"
    | HoldsLater() => "later"
    | HoldsBroken() => "broken"

fun ended_name(e: Ended): string =
    case+ e of
    | EndedDone() => "done"
    | EndedBoth() => "both"
    | EndedBothLost() => "both_lost"
    | EndedForeign() => "foreign"
    | EndedGone() => "gone"
    | EndedFailed() => "failed"

fun other_name(o: Other): string =
    case+ o of
    | OtherNothing() => "nothing"
    | OtherWrites() => "writes"
    | OtherPuts() => "puts"
    | OtherRemoves() => "removes"

fun trouble_name(t: Trouble): string =
    case+ t of
    | TroubleNone() => "none"
    | TroubleFails() => "fails"
    | TroubleEnds() => "ends"

fun lack_name(l: MemoryLack): string =
    case+ l of
    | LacksNothing() => "nothing"
    | LacksSwap() => "swap"
    | LacksNewNames() => "new_names"

fun start_name(s: NoteStart): string =
    case+ s of
    | NoteThere() => "there"
    | NoteNot() => "not_there"

(* before=<call>:<what it is>: the other program acts before that call; at= the call with the trouble. *)
fun break_told(rule: Rule, hole: string, run: Run, left: Left): void = let
    val () = print!("event=note_replace_order rule=", rule_name(rule), " hole=", hole)
    val () = print!(" lacks=", lack_name(run.lack))
    val () = print!(" note_was=", start_name(run.start), " other=", other_name(run.other))
    val () = print!(" before=", run.other_at, ":", memory_call_name(run.other_at))
    val () = print!(" trouble=", trouble_name(run.trouble))
    val () = print!(" at=", run.trouble_at, ":", memory_call_name(run.trouble_at))
    val () = print!(" ended=", ended_name(left.ended))
in
    println!(
        " note=",
        holds_name(left.note),
        " theirs=",
        left.theirs,
        " seen=",
        left.seen,
        " hidden=",
        left.hidden
    )
end

fun rule_checked(holds: bool, rule: Rule, run: Run, left: Left, tally: &Tally >> _): void =
    if holds then
        ()
    else (
        case+ hole_of(rule, run) of
        | ~Some_vt(hole) => let
                val () = break_told(rule, hole_name(hole), run, left)
            in
                hole_counted(hole, tally)
            end
        | ~None_vt() => let
                val () = break_told(rule, "unknown", run, left)
            in
                tally.unknown := tally.unknown + 1
            end
    )

(* ---- One run ------------------------------------------------------------------------------- *)

fun was_at_start(start: NoteStart): NoteWas =
    case+ start of
    | NoteThere() => NoteWasBytes(need_path(OLD))
    | NoteNot() => NoteWasAbsent()

fun note_now(): NoteWas =
    case+ memory_bytes(NOTE) of
    | ~Some_vt(b) => NoteWasBytes(b)
    | ~None_vt() => NoteWasAbsent()

(* The user goes on with the note as it is and saves it once more; no trouble any more. *)
fun next_save_checked(pf: !Ingress | run: Run, tally: &Tally >> _): void = let
    val () = memory_begins_anew()
    (* what the note itself holds is what the user goes on from *)
    val was_read = is_same(holds_at(NOTE), HoldsTheirs())
    val ended = replaced(pf | note_now(), NEWER)
    val later = left_now(ended)
in
    rule_checked(is_kept(run, later) orelse was_read, RuleOutlivesNextSave(), run, later, tally)
end

(* ---- The vault opened again -------------------------------------------------------------------- *)

(* What goes wrong while it is. *)
datatype Again =
    | AgainCalm
    | AgainFails
    | AgainEnds
    (* the other program puts the note away and a file of its own there *)
    | AgainNotePut
    (* it takes the name the recovered note was to have *)
    | AgainNameTaken

fun name_taken(path: string, at: Sz): void = let
    val () = memory_before(AnyCall(), at, ActRenames(need_path(path), need_path(PUT_AWAY)))
in
    memory_before(AnyCall(), at, ActPuts(need_path(path), need_path(LATER)))
end

fun again_planned(again: Again, at: Sz): void =
    case+ again of
    | AgainCalm() => ()
    | AgainFails() => memory_fails(AnyCall(), at, FaultNoRoom())
    | AgainEnds() => memory_ends(AnyCall(), at)
    | AgainNotePut() => name_taken(NOTE, at)
    | AgainNameTaken() => name_taken(RECOVERED, at)

fun opened(pf: !Ingress | again: Again, at: Sz): void = let
    val () = memory_begins_anew()
    val () = again_planned(again, at)
    val vault = need_path(FOLDER)
    val () = recovered_free(ingress_recover_notes(pf | vault))
in
    buf_free(vault)
end

(* What must be there once the vault was opened without trouble. *)
fun opened_checked(run: Run, was_seen: bool, tally: &Tally >> _): void = let
    val left = left_now(EndedFailed())
    val seen = (if was_seen then is_seen(run, left) else true): bool
    val () = tally.recoveries := tally.recoveries + 1
    val () = rule_checked(left.hidden = 0, RuleNothingHidden(), run, left, tally)
in
    rule_checked(seen, RuleSeen(), run, left, tally)
end

(* The files as they were once, to start from again. *)
datavtype Kept(int) =
    | KeptNil(0) of ()
    | {n:nat} KeptCons(n + 1) of (Buf, Buf, Kept(n))

vtypedef KeptFiles = [k:nat] Kept(k)

fun files_kept{n,k:nat} .<n>. (names: Names(n), kept: Kept(k)): KeptFiles =
    case+ names of
    | ~NamesNil() => kept
    | ~NamesCons(name, _, rest) => let
            val () = buf_terminate(name)
            val path = need_path_in(FOLDER, buf_cstr(name))
            val () = buf_free(name)
        in
            case+ memory_bytes(buf_cstr(path)) of
            | ~Some_vt(b) => files_kept(rest, KeptCons(path, b, kept))
            | ~None_vt() => let
                    val () = buf_free(path)
                in
                    files_kept(rest, kept)
                end
        end

fun kept_free{n:nat} .<n>. (files: Kept(n)): void =
    case+ files of
    | ~KeptNil() => ()
    | ~KeptCons(path, b, rest) => let
            val () = buf_free(path)
            val () = buf_free(b)
        in
            kept_free(rest)
        end

fun files_put{n:nat} .<n>. (files: !Kept(n)): bool =
    case+ files of
    | KeptNil() => true
    | KeptCons(path, b, rest) =>
        if memory_other(ActPuts(need_path_of(path), need_path_of(b))) then
            files_put(rest)
        else
            false

fun files_again{n:nat}(lack: MemoryLack, files: !Kept(n)): bool = let
    val () = memory_start()
    val () = memory_lacks(lack)
in
    if memory_other(ActMakesDir(need_path(FOLDER))) then
        files_put(files)
    else
        false
end

(* A file that another program put there while the vault was opened is there still. *)
fun later_is_there(again: Again): bool =
    case+ again of
    | AgainCalm() => true
    | AgainFails() => true
    | AgainEnds() => true
    | AgainNotePut() => is_same(holds_at(NOTE), HoldsLater())
    | AgainNameTaken() => is_same(holds_at(RECOVERED), HoldsLater())

(* The vault is opened with that trouble at every call from the kth on, and then without. *)
fun openings_run{n:nat}{k:pos | k <= CALLS_MAX} .<CALLS_MAX-k>. (
    pf: !Ingress | k: int(k),
    run: Run,
    files: !Kept(n),
    again: Again,
    tally: &Tally >> _
): void = let
    val made = files_again(run.lack, files)
    val () = if not(made) then tally.unknown := tally.unknown + 1
    val before = left_now(EndedFailed())
    val () = opened(pf | again, k)
    val was_met = memory_planned() = 0
    val () =
        if was_met then let
            val taken = has_new_names(run.lack)
            val left = left_now(EndedFailed())
            val there = (if taken then later_is_there(again) else true): bool
            val () = rule_checked(there, RuleTakesNoName(), run, left, tally)
            val () = opened(pf | AgainCalm(), 0)
        in
            opened_checked(run, before.theirs, tally)
        end else
            ()
in
    if not(was_met) then
        ()
    else if k < CALLS_MAX then
        openings_run(pf | k + 1, run, files, again, tally)
    else
        ()
end

(* The files a run left, opened with every trouble. *)
fun openings_all{n:nat}(pf: !Ingress | run: Run, files: Kept(n), tally: &Tally >> _): void = let
    val () = openings_run(pf | 1, run, files, AgainFails(), tally)
    val () = openings_run(pf | 1, run, files, AgainEnds(), tally)
    val () = openings_run(pf | 1, run, files, AgainNotePut(), tally)
    val () = openings_run(pf | 1, run, files, AgainNameTaken(), tally)
in
    kept_free(files)
end

(* The vault opened again after the run: without trouble, and when a file waits there with every trouble. *)
fun opening_checked(pf: !Ingress | run: Run, left: Left, tally: &Tally >> _): void = let
    val files = files_kept(memory_names(FOLDER), KeptNil())
    val () = opened(pf | AgainCalm(), 0)
    val now = left_now(EndedFailed())
    val () = rule_checked(is_whole(run, now), RuleWhole(), run, now, tally)
    val () = opened_checked(run, true, tally)
in
    if left.hidden > 0 then
        openings_all(pf | run, files, tally)
    else
        kept_free(files)
end

(* ---- One run ------------------------------------------------------------------------------------ *)

fun rules_checked(pf: !Ingress | run: Run, tally: &Tally >> _): void = let
    val made = system_made(run.lack, run.start)
    val () = if not(made) then tally.unknown := tally.unknown + 1
    val () = run_planned(run)
    val ended = replaced(pf | was_at_start(run.start), MINE)
    val calls = memory_calls()
    val () = if calls > tally.longest then tally.longest := calls
in
    (* a plan that is not met is no run: fewer calls were made *)
    if memory_planned() > 0 then
        ()
    else let
        val left = left_now(ended)
        val () = tally.runs := tally.runs + 1
        val () = (
            case+ ended of
            | EndedBoth() => tally.both := tally.both + 1
            | EndedBothLost() => ()
            | EndedDone() => ()
            | EndedForeign() => ()
            | EndedGone() => ()
            | EndedFailed() => ()
        ): void
        val () = rule_checked(is_whole_at_once(run, left), RuleWhole(), run, left, tally)
        val () = rule_checked(is_kept(run, left), RuleKept(), run, left, tally)
        val () = rule_checked(is_told_right(run, left), RuleToldRight(), run, left, tally)
        val () = rule_checked(is_tidy(run, left), RuleTidy(), run, left, tally)
        val () = opening_checked(pf | run, left, tally)
        (* and once more without an opening between *)
        val made = system_made(run.lack, run.start)
        val () = if not(made) then tally.unknown := tally.unknown + 1
        val () = run_planned(run)
        val _ = replaced(pf | was_at_start(run.start), MINE)
    in
        next_save_checked(pf | run, tally)
    end
end

(* ---- All runs ------------------------------------------------------------------------------- *)

(* The trouble at every call from the kth on, as far as calls are made. *)
fun troubles_run{k:pos | k <= CALLS_MAX} .<CALLS_MAX-k>. (
    pf: !Ingress | k: int(k),
    lack: MemoryLack,
    start: NoteStart,
    other: Other,
    other_at: Sz,
    trouble: Trouble,
    tally: &Tally >> _
): void = let
    val run: Run = @{
        lack = lack,
        start = start,
        other = other,
        other_at = other_at,
        trouble = trouble,
        trouble_at = k
    }
    val () = rules_checked(pf | run, tally)
    val was_made = not(cstr_same(memory_call_name(k), "none"))
in
    if k < CALLS_MAX then (
        if was_made then
            troubles_run(pf | k + 1, lack, start, other, other_at, trouble, tally)
        else
            ()
    ) else
        ()
end

fun trouble_kinds_run(
    pf: !Ingress | lack: MemoryLack,
    start: NoteStart,
    other: Other,
    other_at: Sz,
    tally: &Tally >> _
): void = let
    val run: Run = @{
        lack = lack,
        start = start,
        other = other,
        other_at = other_at,
        trouble = TroubleNone(),
        trouble_at = 0
    }
    val () = rules_checked(pf | run, tally)
    val () = troubles_run(pf | 1, lack, start, other, other_at, TroubleFails(), tally)
in
    troubles_run(pf | 1, lack, start, other, other_at, TroubleEnds(), tally)
end

(* The other program before every call there may be. *)
fun others_run{k:nat | k <= CALLS_MAX} .<k>. (
    pf: !Ingress | k: int(k),
    lack: MemoryLack,
    start: NoteStart,
    other: Other,
    tally: &Tally >> _
): void =
    if k > 0 then let
        val () = trouble_kinds_run(pf | lack, start, other, k, tally)
    in
        others_run(pf | k - 1, lack, start, other, tally)
    end

fun start_run(pf: !Ingress | lack: MemoryLack, start: NoteStart, tally: &Tally >> _): void = let
    val () = trouble_kinds_run(pf | lack, start, OtherNothing(), 0, tally)
    val () = others_run(pf | CALLS_MAX, lack, start, OtherWrites(), tally)
    val () = others_run(pf | CALLS_MAX, lack, start, OtherPuts(), tally)
in
    others_run(pf | CALLS_MAX, lack, start, OtherRemoves(), tally)
end

(* ---- The plain write ----------------------------------------------------------------------------- *)

fun written(pf: !Ingress | text: string): Ended = let
    val answer =
        ingress_answer(pf | NeedWrite(WriteNotePhysical(), need_path(NOTE), need_path(text)))
in
    case+ answer_written(answer) of
    | ~EffectDone() => EndedDone()
    | ~EffectFailed(_) => EndedFailed()
end

fun write_checked(pf: !Ingress | run: Run, tally: &Tally >> _): void = let
    val made = system_made(run.lack, run.start)
    val () = if not(made) then tally.unknown := tally.unknown + 1
    val () = run_planned(run)
    val ended = written(pf | MINE)
in
    if memory_planned() > 0 then
        ()
    else let
        val left = left_now(ended)
        val () = tally.runs := tally.runs + 1
        val () = rule_checked(is_whole(run, left), RuleWhole(), run, left, tally)
        val () = rule_checked(is_told_right(run, left), RuleToldRight(), run, left, tally)
    in
        rule_checked(is_tidy(run, left), RuleTidy(), run, left, tally)
    end
end

fun writes_run{k:nat | k <= CALLS_MAX} .<k>. (
    pf: !Ingress | k: int(k),
    lack: MemoryLack,
    start: NoteStart,
    trouble: Trouble,
    tally: &Tally >> _
): void =
    if k > 0 then let
        val run: Run = @{
            lack = lack,
            start = start,
            other = OtherNothing(),
            other_at = 0,
            trouble = trouble,
            trouble_at = k
        }
        val () = write_checked(pf | run, tally)
    in
        writes_run(pf | k - 1, lack, start, trouble, tally)
    end

(* ---- The contract ----------------------------------------------------------------------------------- *)

(* A hole that nothing falls into any more is mended: its case leaves Hole. *)
fun hole_met(hole: Hole, orders: Nat): Nat = let
    val () = println!("hole=", hole_name(hole), " orders=", orders)
in
    test_miss(orders > 0)
end

fun system_run(pf: !Ingress | lack: MemoryLack, tally: &Tally >> _): void = let
    val () = start_run(pf | lack, NoteThere(), tally)
    val () = start_run(pf | lack, NoteNot(), tally)
    val () = writes_run(pf | CALLS_MAX, lack, NoteThere(), TroubleFails(), tally)
    val () = writes_run(pf | CALLS_MAX, lack, NoteThere(), TroubleEnds(), tally)
    val () = writes_run(pf | CALLS_MAX, lack, NoteNot(), TroubleFails(), tally)
in
    writes_run(pf | CALLS_MAX, lack, NoteNot(), TroubleEnds(), tally)
end

implement main0() = let
    val (pf | ()) = ingress_open()
    val before = mem_live()
    var tally: Tally = @{
        runs = 0,
        recoveries = 0,
        longest = 0,
        unknown = 0,
        both = 0,
        no_new_names = 0
    }
    val () = system_run(pf | LacksNothing(), tally)
    val () = system_run(pf | LacksSwap(), tally)
    val () = system_run(pf | LacksNewNames(), tally)
    val () = memory_start()
    val errors =
        tally.unknown
            + hole_met(HoleNoNewNames(), tally.no_new_names)
            + test_miss(tally.runs > 5000)
            + test_miss(tally.recoveries > tally.runs)
            + test_miss(tally.both > 0)
            + test_miss(tally.longest < CALLS_MAX)
            + test_miss(before = mem_live())
    prval () = ingress_close(pf)
    val () = println!(
        "runs=",
        tally.runs,
        " recoveries=",
        tally.recoveries,
        " both=",
        tally.both,
        " longest=",
        tally.longest
    )
in
    println!("event=memory_replace_contracts errors=", errors)
end
