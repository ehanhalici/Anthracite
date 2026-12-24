(* The cells of the system in memory and the plan of a test. The cells are made when the program starts
   (dynload in its main file). *)
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "os/changes.sats"
staload "os_memory/memory_tree.sats"
staload "os_memory/memory_act.sats"
staload "os_memory/memory_os.sats"

fn one_more(n: Sz):<> Sz = if n < SZ_MAX_VALUE then n + 1 else n

(* ---- The plan ------------------------------------------------------------------ *)

datavtype Planned =
    | PlannedFault of (MemoryFault)
    | PlannedEnd of ()
    | PlannedBefore of (MemoryAct)
    | PlannedAfter of (MemoryAct)

(* the call meant, how many of them are still to come, the last being the one *)
datavtype Plans(int) =
    | PlansNil(0) of ()
    | {n:nat} PlansCons(n + 1) of (MemoryCall, Sz, Planned, Plans(n))

vtypedef AnyPlans = [n:nat] Plans(n)

datavtype Acts(int) =
    | ActsNil(0) of ()
    | {n:nat} ActsCons(n + 1) of (MemoryAct, Acts(n))

vtypedef AnyActs = [n:nat] Acts(n)

datatype MemoryLife =
    | MemoryRuns
    | MemoryEnded

typedef Life = @{
    calls = Sz,
    life = MemoryLife,
    lack = MemoryLack
}

fun planned_free(p: Planned):<1> void =
    case+ p of
    | ~PlannedFault(_) => ()
    | ~PlannedEnd() => ()
    | ~PlannedBefore(a) => act_free(a)
    | ~PlannedAfter(a) => act_free(a)

fun plans_free{n:nat} .<n>. (xs: Plans(n)):<1> void =
    case+ xs of
    | ~PlansNil() => ()
    | ~PlansCons(_, _, p, rest) => let
            val () = planned_free(p)
        in
            plans_free(rest)
        end

fun acts_free{n:nat} .<n>. (xs: Acts(n)):<1> void =
    case+ xs of
    | ~ActsNil() => ()
    | ~ActsCons(a, rest) => let
            val () = act_free(a)
        in
            acts_free(rest)
        end

fun plans_count{n:nat} .<n>. (xs: !Plans(n), count: Sz):<1> Sz =
    case+ xs of
    | PlansNil() => count
    | PlansCons(_, _, _, rest) => plans_count(rest, one_more(count))

fun handles_free{n:nat} .<n>. (xs: Handles(n)):<1> void =
    case+ xs of
    | ~HandlesNil() => ()
    | ~HandlesCons(_, _, names, rest) => let
            val () = names_free(names)
        in
            handles_free(rest)
        end

fun handles_count{n:nat} .<n>. (xs: !Handles(n), count: Sz):<1> Sz =
    case+ xs of
    | HandlesNil() => count
    | HandlesCons(_, _, _, rest) => handles_count(rest, one_more(count))

(* ---- The cells ----------------------------------------------------------------- *)

val the_tree = ref_make_elt<Tree>(tree_make())

val the_journal = ref_make_elt<Journal>(journal_make())

val the_handles = ref_make_elt<OpenDirs>(HandlesNil())

val the_plans = ref_make_elt<AnyPlans>(PlansNil())

(* What waits for the end of the call that is going on. *)
val the_acts_after = ref_make_elt<AnyActs>(ActsNil())

val the_life = ref_make_elt<Life>(@{calls = 0, life = MemoryRuns(), lack = LacksNothing()})

(* What the calls were, the last first. *)
datavtype Called(int) =
    | CalledNil(0) of ()
    | {n:nat} CalledCons(n + 1) of (Sz, MemoryCall, Called(n))

vtypedef AllCalled = [n:nat] Called(n)

val the_called = ref_make_elt<AllCalled>(CalledNil())

fun called_free{n:nat} .<n>. (xs: Called(n)):<1> void =
    case+ xs of
    | ~CalledNil() => ()
    | ~CalledCons(_, _, rest) => called_free(rest)

implement tree_lent() = let
    val (at, give_back | cell) = ref_vtakeout(the_tree)
in
    ((at, give_back) | cell)
end

implement journal_lent() = let
    val (at, give_back | cell) = ref_vtakeout(the_journal)
in
    ((at, give_back) | cell)
end

implement handles_lent() = let
    val (at, give_back | cell) = ref_vtakeout(the_handles)
in
    ((at, give_back) | cell)
end

(* ---- The runner ----------------------------------------------------------------- *)

(* The plans to come, all taken out; and one more. *)
fn plans_taken():<1> AnyPlans = let
    var plans: AnyPlans = PlansNil()
    val () = ref_exch_elt<AnyPlans>(the_plans, plans)
in
    plans
end

fn plan(call: MemoryCall, nth: Sz, p: Planned):<1> void = let
    val (at, give_back | cell) = ref_vtakeout(the_plans)
    val () = !cell := PlansCons(call, nth, p, !cell)
    prval () = give_back(at)
in
end

implement memory_begins_anew() = let
    val () = plans_free(plans_taken())
    var after: AnyActs = ActsNil()
    val () = ref_exch_elt<AnyActs>(the_acts_after, after)
    val () = acts_free(after)
    var handles: OpenDirs = HandlesNil()
    val () = ref_exch_elt<OpenDirs>(the_handles, handles)
    val () = handles_free(handles)
    val life = ref_get_elt<Life>(the_life)
in
    ref_set_elt<Life>(the_life, @{calls = life.calls, life = MemoryRuns(), lack = life.lack})
end

implement memory_lacks(lack) = let
    val life = ref_get_elt<Life>(the_life)
in
    ref_set_elt<Life>(the_life, @{calls = life.calls, life = life.life, lack = lack})
end

implement memory_start() = let
    val () = memory_begins_anew()
    var tree: Tree = tree_make()
    val () = ref_exch_elt<Tree>(the_tree, tree)
    val () = tree_free(tree)
    var journal: Journal = journal_make()
    val () = ref_exch_elt<Journal>(the_journal, journal)
    val () = journal_free(journal)
    var called: AllCalled = CalledNil()
    val () = ref_exch_elt<AllCalled>(the_called, called)
    val () = called_free(called)
in
    ref_set_elt<Life>(the_life, @{calls = 0, life = MemoryRuns(), lack = LacksNothing()})
end

implement memory_fails(call, nth, why) = plan(call, nth, PlannedFault(why))

implement memory_ends(call, nth) = plan(call, nth, PlannedEnd())

implement memory_before(call, nth, a) = plan(call, nth, PlannedBefore(a))

implement memory_after(call, nth, a) = plan(call, nth, PlannedAfter(a))

implement memory_other(a) = let
    val (tree_at, tree_back | tree) = ref_vtakeout(the_tree)
    val (journal_at, journal_back | journal) = ref_vtakeout(the_journal)
    val took = act_done(!tree, !journal, a)
    prval () = tree_back(tree_at)
    prval () = journal_back(journal_at)
in
    took
end

implement memory_calls() = let
    val life = ref_get_elt<Life>(the_life)
in
    life.calls
end

fn call_name(call: MemoryCall):<> string =
    case+ call of
    | AnyCall() => "any"
    | CallRead() => "read"
    | CallStamp() => "stamp"
    | CallAsk() => "ask"
    | CallWrite() => "write"
    | CallMakeDir() => "make_dir"
    | CallRename() => "rename"
    | CallRenameNew() => "rename_new"
    | CallSwap() => "swap"
    | CallUnlink() => "unlink"
    | CallRemoveDir() => "remove_dir"
    | CallCopy() => "copy"
    | CallTimes() => "times"
    | CallKeep() => "keep"
    | CallOpenDir() => "open_dir"
    | CallNextEntry() => "next_entry"
    | CallWatch() => "watch"
    | CallPoll() => "poll"

fun called_name{n:nat} .<n>. (xs: !Called(n), wanted: Sz):<1> string =
    case+ xs of
    | CalledNil() => "none"
    | CalledCons(number, call, rest) =>
        if number = wanted then
            call_name(call)
        else
            called_name(rest, wanted)

implement memory_call_name(number) = let
    val (at, give_back | cell) = ref_vtakeout(the_called)
    val name = called_name(!cell, number)
    prval () = give_back(at)
in
    name
end

implement memory_bytes(path) = let
    val (at, give_back | cell) = ref_vtakeout(the_tree)
    val id = tree_at(!cell, path, LinkFollowed())
    val bytes = tree_bytes(!cell, id)
    prval () = give_back(at)
in
    bytes
end

implement memory_names(path) = let
    val (at, give_back | cell) = ref_vtakeout(the_tree)
    val id = tree_at(!cell, path, LinkFollowed())
    val names = tree_names(!cell, id)
    prval () = give_back(at)
in
    names
end

implement memory_planned() = let
    val (at, give_back | cell) = ref_vtakeout(the_plans)
    val count = plans_count(!cell, 0)
    prval () = give_back(at)
in
    count
end

implement memory_changes() = let
    val (at, give_back | cell) = ref_vtakeout(the_journal)
    val latest = journal_latest(!cell)
    prval () = give_back(at)
in
    latest
end

implement memory_open_dirs() = let
    val (at, give_back | cell) = ref_vtakeout(the_handles)
    val count = handles_count(!cell, 0)
    prval () = give_back(at)
in
    count
end

(* ---- A call -------------------------------------------------------------------- *)

fn call_number(call: MemoryCall):<> [c:nat] int(c) =
    case+ call of
    | AnyCall() => 0
    | CallRead() => 1
    | CallStamp() => 2
    | CallAsk() => 3
    | CallWrite() => 4
    | CallMakeDir() => 5
    | CallRename() => 6
    | CallRenameNew() => 7
    | CallSwap() => 8
    | CallUnlink() => 9
    | CallRemoveDir() => 10
    | CallCopy() => 11
    | CallTimes() => 12
    | CallKeep() => 13
    | CallOpenDir() => 14
    | CallNextEntry() => 15
    | CallWatch() => 16
    | CallPoll() => 17

fn is_meant(planned: MemoryCall, call: MemoryCall):<> bool = let
    val meant = call_number(planned)
in
    if meant = 0 then
        true
    else
        meant = call_number(call)
end

(* The plans split at this call: those still to come, their counts one lower where the call is one of
   theirs, and those that are due now, in the order they were made. *)
fun plans_split{n,a,b:nat} .<n>. (
    xs: Plans(n),
    call: MemoryCall,
    coming: Plans(a),
    due: Plans(b)
):<1> @(AnyPlans, AnyPlans) =
    case+ xs of
    | ~PlansNil() => @(coming, due)
    | ~PlansCons(planned, left, p, rest) =>
        if not(is_meant(planned, call)) then
            plans_split(rest, call, PlansCons(planned, left, p, coming), due)
        else if left > 1 then
            plans_split(rest, call, PlansCons(planned, left - 1, p, coming), due)
        else
            plans_split(rest, call, coming, PlansCons(planned, 0, p, due))

(* The list the other way round, so a plan made first stays the last of the list. *)
fun plans_reverse{n,k:nat} .<n>. (xs: Plans(n), done: Plans(k)):<1> Plans(n + k) =
    case+ xs of
    | ~PlansNil() => done
    | ~PlansCons(call, left, p, rest) => plans_reverse(rest, PlansCons(call, left, p, done))

fn fault_answer(why: MemoryFault):<> CallAnswer =
    case+ why of
    | FaultNoRoom() => CallFails()
    | FaultCutShort() => CallFails()
    | FaultNoRight() => CallNotAllowed()

fn act_after(a: MemoryAct):<1> void = let
    val (at, give_back | cell) = ref_vtakeout(the_acts_after)
    val () = !cell := ActsCons(a, !cell)
    prval () = give_back(at)
in
end

fn life_ends():<1> void = let
    val life = ref_get_elt<Life>(the_life)
in
    ref_set_elt<Life>(the_life, @{calls = life.calls, life = MemoryEnded(), lack = life.lack})
end

(* What was planned for this call, in turn: the answer is that of the last fault. *)
fun plans_met{n:nat} .<n>. (due: Plans(n), answer: CallAnswer):<1> CallAnswer =
    case+ due of
    | ~PlansNil() => answer
    | ~PlansCons(_, _, p, rest) =>
        case+ p of
        | ~PlannedFault(why) => plans_met(rest, fault_answer(why))
        | ~PlannedEnd() => let
                val () = life_ends()
            in
                plans_met(rest, CallFails())
            end
        | ~PlannedBefore(a) => let
                (* an act that finds nothing to act on changes nothing: the runner looks at what is left *)
                val _ = memory_other(a)
            in
                plans_met(rest, answer)
            end
        | ~PlannedAfter(a) => let
                val () = act_after(a)
            in
                plans_met(rest, answer)
            end

fn call_noted(number: Sz, call: MemoryCall):<1> void = let
    val (at, give_back | cell) = ref_vtakeout(the_called)
    val () = !cell := CalledCons(number, call, !cell)
    prval () = give_back(at)
in
end

(* Whether the file system has no such call. *)
fn is_lacking(lack: MemoryLack, call: MemoryCall):<> bool = let
    val asked = call_number(call)
    val is_swap = asked = call_number(CallSwap())
in
    case+ lack of
    | LacksNothing() => false
    | LacksSwap() => is_swap
    | LacksNewNames() =>
        if is_swap then
            true
        else
            asked = call_number(CallRenameNew())
end

(* A call the file system does not have fails whatever was planned for it. *)
fn unless_lacking(lack: MemoryLack, call: MemoryCall, answer: CallAnswer):<> CallAnswer =
    if is_lacking(lack, call) then
        CallFails()
    else
        answer

implement call_begins(call) = let
    val life = ref_get_elt<Life>(the_life)
    val number = one_more(life.calls)
    val () = ref_set_elt<Life>(the_life, @{calls = number, life = life.life, lack = life.lack})
    val () = call_noted(number, call)
in
    case+ life.life of
    | MemoryEnded() => CallFails()
    | MemoryRuns() => let
            val @(coming, due) = plans_split(plans_taken(), call, PlansNil(), PlansNil())
            var again: AnyPlans = plans_reverse(coming, PlansNil())
            val () = ref_exch_elt<AnyPlans>(the_plans, again)
            val () = plans_free(again)
        in
            unless_lacking(life.lack, call, plans_met(due, CallGoes()))
        end
end

fun acts_done{n:nat} .<n>. (xs: Acts(n)):<1> void =
    case+ xs of
    | ~ActsNil() => ()
    | ~ActsCons(a, rest) => let
            (* as in plans_met *)
            val _ = memory_other(a)
        in
            acts_done(rest)
        end

implement call_ends() = let
    var after: AnyActs = ActsNil()
    val () = ref_exch_elt<AnyActs>(the_acts_after, after)
in
    acts_done(after)
end
