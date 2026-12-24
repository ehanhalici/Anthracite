(* The replacement of a note (src/ingress, NeedReplace) over the system in memory: every call it makes
   fails once, or is the last one before the program ends, while another program writes, replaces or removes
   the note before any of its calls. In every order of the two:
     - the note is whole: what it held, the new text or what the other program wrote, and it is there unless
       the other program removed it;
     - what the other program wrote is still there, in the note or beside it, and it is there still when the
       program, begun anew or not, saves the note once more;
     - done means that the note does not hold the old text any more, any other answer that it does not hold
       the new one;
     - nothing stays beside the note when no call failed.
   Where src/ingress is known not to keep this is listed (Hole): any other order that breaks a rule is an
   error, and so is a hole that no order finds any more. The plain write (WriteNotePhysical), which compares
   nothing, is asked for the first and the last rule. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os_memory/memory_act.sats"
staload "os_memory/memory_os.sats"

dynload "os_memory/memory_os.dats"

macdef FOLDER = "/kasa"
macdef NOTE = "/kasa/not.md"
macdef BESIDE = "/kasa/komşu.md"
macdef STAGED = "/kasa/.anthracite.tmp"

macdef OLD = "eski\n"
macdef MINE = "benim yazdığım\n"
macdef THEIRS = "onların yazdığı\n"

macdef NEWER = "daha sonra\n"

(* No replacement makes so many calls (checked). *)
#define CALLS_MAX 24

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
    start = NoteStart,
    other = Other,
    other_at = Sz,
    trouble = Trouble,
    trouble_at = Sz
}

datatype Ended =
    | EndedDone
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
                else
                    HoldsBroken()
            ): Holds
            val () = buf_free(b)
        in
            h
        end

(* The folder with another note in it, and the note itself, which keeps a creation time: whether all is there. *)
fun system_made(start: NoteStart): bool = let
    val () = memory_start()
    val folder = memory_other(ActMakesDir(need_path(FOLDER)))
    val beside = memory_other(ActPuts(need_path(BESIDE), need_path(OLD)))
    val note = (
        case+ start of
        | NoteThere() =>
            if memory_other(ActPuts(need_path(NOTE), need_path(OLD))) then
                memory_other(ActKeeps(need_path(NOTE), 77L, 7))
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
    | HoldsBroken() => 5

fun is_same(a: Holds, b: Holds): bool = holds_number(a) = holds_number(b)

(* What is there after a run. *)
typedef Left = @{
    ended = Ended,
    note = Holds,
    staged = Holds
}

fun left_now(ended: Ended): Left =
    @{ended = ended, note = holds_at(NOTE), staged = holds_at(STAGED)}

fun is_whole(run: Run, left: Left): bool =
    case+ left.note of
    | HoldsOld() => true
    | HoldsMine() => true
    | HoldsTheirs() => true
    | HoldsNewer() => false
    | HoldsBroken() => false
    | HoldsNothing() => is_removal(run.other) orelse is_new(run.start)

fun is_kept(run: Run, left: Left): bool =
    if is_writing(run.other) then
        is_same(left.note, HoldsTheirs()) orelse is_same(left.staged, HoldsTheirs())
    else
        true

(* Done means that the old text is gone, any other answer that the new one is not there. The program that
   ended gave no answer. *)
fun is_told_right(run: Run, left: Left): bool =
    if is_ending(run.trouble) then
        true
    else if is_done(left.ended) then
        not(is_same(left.note, HoldsOld()))
    else
        not(is_same(left.note, HoldsMine()))

fun is_tidy(run: Run, left: Left): bool =
    if is_calm(run.trouble) then
        is_same(left.staged, HoldsNothing())
    else
        true

(* ---- What is known not to be kept ---------------------------------------------------------- *)

(* The orders in which src/ingress/ingress_need.dats loses their text or tells of the note wrongly. *)
datatype Hole =
    (* Their file came out of the note, and the change of places back is refused: the note holds the new text
     and the answer says it does not (put_back). *)
    | HoleNoWayBack
    (* The way back worked, but the stamp of what came out cannot be had: that is taken for a newer file of
     theirs, so the two change places a third time and their text is deleted (put_back, is_stamped). *)
    | HoleNoStamp
    (* The first change of places is refused, and they write after the comparison that takes its place:
     the rename goes over their text (staged_renamed says so). *)
    | HoleNoSwap
    (* The new note's name is taken, and the question whether it is there is not answered: that is taken for
     "no", and the rename goes over their text (staged_new, path_exists). *)
    | HoleNotAsked
    (* The rename to a free name is refused, and they make the note after it was asked for. *)
    | HoleNoFreeName
    (* Their text waits beside the note (the program ended after the change of places, or HoleNoWayBack), and
     the next save writes its own text there (text_staged). *)
    | HoleNextSave

fun hole_name(hole: Hole): string =
    case+ hole of
    | HoleNoWayBack() => "no_way_back"
    | HoleNoStamp() => "no_stamp"
    | HoleNoSwap() => "no_swap"
    | HoleNotAsked() => "not_asked"
    | HoleNoFreeName() => "no_free_name"
    | HoleNextSave() => "next_save"

(* How many orders fell into each hole, how many into none, and the runs. *)
typedef Tally = @{
    runs = Nat,
    longest = Sz,
    unknown = Nat,
    no_way_back = Nat,
    no_stamp = Nat,
    no_swap = Nat,
    not_asked = Nat,
    no_free_name = Nat,
    next_save = Nat
}

fun hole_counted(hole: Hole, tally: &Tally >> _): void =
    case+ hole of
    | HoleNoWayBack() => tally.no_way_back := tally.no_way_back + 1
    | HoleNoStamp() => tally.no_stamp := tally.no_stamp + 1
    | HoleNoSwap() => tally.no_swap := tally.no_swap + 1
    | HoleNotAsked() => tally.not_asked := tally.not_asked + 1
    | HoleNoFreeName() => tally.no_free_name := tally.no_free_name + 1
    | HoleNextSave() => tally.next_save := tally.next_save + 1

(* The rules, by what they ask. *)
datatype Rule =
    | RuleWhole
    | RuleKept
    | RuleToldRight
    | RuleTidy
    | RuleOutlivesNextSave

fun rule_name(rule: Rule): string =
    case+ rule of
    | RuleWhole() => "note_is_whole"
    | RuleKept() => "their_text_is_kept"
    | RuleToldRight() => "answer_is_right"
    | RuleTidy() => "nothing_is_left"
    | RuleOutlivesNextSave() => "their_text_outlives_the_next_save"

(* The hole a lost text fell into: which call failed. *)
fun hole_of_loss(run: Run): Option_vt(Hole) = let
    val failed = memory_call_name(run.trouble_at)
    val is_there = not(is_new(run.start))
in
    if not(is_failing(run.trouble)) then
        None_vt()
    else if is_there andalso cstr_same(failed, "stamp") then
        Some_vt(HoleNoStamp())
    else if is_there andalso cstr_same(failed, "swap") then
        Some_vt(HoleNoSwap())
    else if not(is_there) andalso cstr_same(failed, "ask") then
        Some_vt(HoleNotAsked())
    else if not(is_there) andalso cstr_same(failed, "rename_new") then
        Some_vt(HoleNoFreeName())
    else
        None_vt()
end

(* A wrong answer: the change of places back is the swap that failed, or the stamp after it. *)
fun hole_of_answer(run: Run): Option_vt(Hole) = let
    val failed = memory_call_name(run.trouble_at)
in
    if not(is_failing(run.trouble)) then
        None_vt()
    else if cstr_same(failed, "swap") then
        Some_vt(HoleNoWayBack())
    else if cstr_same(failed, "stamp") then
        Some_vt(HoleNoStamp())
    else
        None_vt()
end

fun hole_of(rule: Rule, run: Run): Option_vt(Hole) =
    case+ rule of
    | RuleWhole() => None_vt()
    | RuleTidy() => None_vt()
    | RuleKept() => hole_of_loss(run)
    | RuleToldRight() => hole_of_answer(run)
    | RuleOutlivesNextSave() => Some_vt(HoleNextSave())

(* ---- The report --------------------------------------------------------------------------- *)

fun holds_name(h: Holds): string =
    case+ h of
    | HoldsNothing() => "nothing"
    | HoldsOld() => "old"
    | HoldsMine() => "mine"
    | HoldsTheirs() => "theirs"
    | HoldsNewer() => "newer"
    | HoldsBroken() => "broken"

fun ended_name(e: Ended): string =
    case+ e of
    | EndedDone() => "done"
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

fun start_name(s: NoteStart): string =
    case+ s of
    | NoteThere() => "there"
    | NoteNot() => "not_there"

(* before=<call>:<what it is>: the other program acts before that call; at= the call with the trouble. *)
fun break_told(rule: Rule, hole: string, run: Run, left: Left): void = let
    val () = print!("event=note_replace_order rule=", rule_name(rule), " hole=", hole)
    val () = print!(" note_was=", start_name(run.start), " other=", other_name(run.other))
    val () = print!(" before=", run.other_at, ":", memory_call_name(run.other_at))
    val () = print!(" trouble=", trouble_name(run.trouble))
    val () = print!(" at=", run.trouble_at, ":", memory_call_name(run.trouble_at))
    val () = print!(" ended=", ended_name(left.ended))
in
    println!(" note=", holds_name(left.note), " staged=", holds_name(left.staged))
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

(* The user goes on with the note as it is and saves it once more; no trouble any more. Their text waited
   beside the note: it must be somewhere still. *)
fun next_save_checked(pf: !Ingress | run: Run, left: Left, tally: &Tally >> _): void = let
    val () = memory_begins_anew()
    val was = (
        case+ memory_bytes(NOTE) of
        | ~Some_vt(b) => NoteWasBytes(b)
        | ~None_vt() => NoteWasAbsent()
    ): NoteWas
    val ended = replaced(pf | was, NEWER)
    val later = left_now(ended)
in
    rule_checked(is_kept(run, later), RuleOutlivesNextSave(), run, later, tally)
end

fun rules_checked(pf: !Ingress | run: Run, tally: &Tally >> _): void = let
    val made = system_made(run.start)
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
        val () = rule_checked(is_whole(run, left), RuleWhole(), run, left, tally)
        val () = rule_checked(is_kept(run, left), RuleKept(), run, left, tally)
        val () = rule_checked(is_told_right(run, left), RuleToldRight(), run, left, tally)
        val () = rule_checked(is_tidy(run, left), RuleTidy(), run, left, tally)
        val is_waiting =
            is_writing(run.other)
                andalso is_same(left.staged, HoldsTheirs())
                andalso not(is_same(left.note, HoldsTheirs()))
    in
        if is_waiting then
            next_save_checked(pf | run, left, tally)
        else
            ()
    end
end

(* ---- All runs ------------------------------------------------------------------------------- *)

(* The trouble at every call from the kth on, as far as calls are made. *)
fun troubles_run{k:pos | k <= CALLS_MAX} .<CALLS_MAX-k>. (
    pf: !Ingress | k: int(k),
    start: NoteStart,
    other: Other,
    other_at: Sz,
    trouble: Trouble,
    tally: &Tally >> _
): void = let
    val run: Run = @{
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
            troubles_run(pf | k + 1, start, other, other_at, trouble, tally)
        else
            ()
    ) else
        ()
end

fun trouble_kinds_run(
    pf: !Ingress | start: NoteStart,
    other: Other,
    other_at: Sz,
    tally: &Tally >> _
): void = let
    val run: Run = @{
        start = start,
        other = other,
        other_at = other_at,
        trouble = TroubleNone(),
        trouble_at = 0
    }
    val () = rules_checked(pf | run, tally)
    val () = troubles_run(pf | 1, start, other, other_at, TroubleFails(), tally)
in
    troubles_run(pf | 1, start, other, other_at, TroubleEnds(), tally)
end

(* The other program before every call there may be. *)
fun others_run{k:nat | k <= CALLS_MAX} .<k>. (
    pf: !Ingress | k: int(k),
    start: NoteStart,
    other: Other,
    tally: &Tally >> _
): void =
    if k > 0 then let
        val () = trouble_kinds_run(pf | start, other, k, tally)
    in
        others_run(pf | k - 1, start, other, tally)
    end

fun start_run(pf: !Ingress | start: NoteStart, tally: &Tally >> _): void = let
    val () = trouble_kinds_run(pf | start, OtherNothing(), 0, tally)
    val () = others_run(pf | CALLS_MAX, start, OtherWrites(), tally)
    val () = others_run(pf | CALLS_MAX, start, OtherPuts(), tally)
in
    others_run(pf | CALLS_MAX, start, OtherRemoves(), tally)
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
    val made = system_made(run.start)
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
    start: NoteStart,
    trouble: Trouble,
    tally: &Tally >> _
): void =
    if k > 0 then let
        val run: Run = @{
            start = start,
            other = OtherNothing(),
            other_at = 0,
            trouble = trouble,
            trouble_at = k
        }
        val () = write_checked(pf | run, tally)
    in
        writes_run(pf | k - 1, start, trouble, tally)
    end

(* ---- The contract ----------------------------------------------------------------------------------- *)

(* A hole that nothing falls into any more is mended: its case leaves Hole. *)
fun hole_met(hole: Hole, orders: Nat): Nat = let
    val () = println!("hole=", hole_name(hole), " orders=", orders)
in
    test_miss(orders > 0)
end

implement main0() = let
    val (pf | ()) = ingress_open()
    val before = mem_live()
    var tally: Tally = @{
        runs = 0,
        longest = 0,
        unknown = 0,
        no_way_back = 0,
        no_stamp = 0,
        no_swap = 0,
        not_asked = 0,
        no_free_name = 0,
        next_save = 0
    }
    val () = start_run(pf | NoteThere(), tally)
    val () = start_run(pf | NoteNot(), tally)
    val () = writes_run(pf | CALLS_MAX, NoteThere(), TroubleFails(), tally)
    val () = writes_run(pf | CALLS_MAX, NoteThere(), TroubleEnds(), tally)
    val () = writes_run(pf | CALLS_MAX, NoteNot(), TroubleFails(), tally)
    val () = writes_run(pf | CALLS_MAX, NoteNot(), TroubleEnds(), tally)
    val () = memory_start()
    val errors =
        tally.unknown
            + hole_met(HoleNoWayBack(), tally.no_way_back)
            + hole_met(HoleNoStamp(), tally.no_stamp)
            + hole_met(HoleNoSwap(), tally.no_swap)
            + hole_met(HoleNotAsked(), tally.not_asked)
            + hole_met(HoleNoFreeName(), tally.no_free_name)
            + hole_met(HoleNextSave(), tally.next_save)
            + test_miss(tally.runs > 300)
            + test_miss(tally.longest < CALLS_MAX)
            + test_miss(before = mem_live())
    prval () = ingress_close(pf)
    val () = println!("runs=", tally.runs, " longest=", tally.longest)
in
    println!("event=memory_replace_contracts errors=", errors)
end
