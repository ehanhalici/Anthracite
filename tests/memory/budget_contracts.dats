#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"

(* The work budget (foundation/budget.sats) on a walk over an offset chain, the shape of
   hostile input it is for: a chain that ends is followed to its end mark and the steps it
   took are spent; a chain that loops ends in a typed rejection when the budget runs out,
   never with the offset it had reached. The budget is the walk's termination metric.
   (Spending an empty or unchecked budget is a type error: budget_*_type_error.) *)

(* The number of failed checks among n. *)
typedef Errors(n:int) = [e:nat | e <= n] int(e)

fun expect(name: string, got: int, want: int): Errors(1) =
    if got = want then
        0
    else let
        val () = println!(
            "event=budget_contract status=failed case=",
            name,
            " got=",
            got,
            " want=",
            want
        )
    in
        1
    end

(* Two chains over the offsets 0..3: one ends after 3 (the end mark ~1), one loops to 0. *)
datatype Chain =
    | ChainEnds of ()
    | ChainLoops of ()

fun hop(chain: Chain, at: int): int =
    case+ chain of
    | ChainEnds() => if at >= 3 then ~1 else at + 1
    | ChainLoops() => if at >= 3 then 0 else at + 1

datatype WalkEnd =
    | WalkReachedEnd of ()
    | WalkExhausted of ()

(* The walk's end and the steps left in its budget. *)
fun walk{n:nat} .<n>. (chain: Chain, at: int, b: Budget(n)): @(WalkEnd, [m:nat | m <= n] int(m)) =
    if at < 0 then
        @(WalkReachedEnd(), budget_left(b))
    else
        case+ budget_check(b) of
        | BudgetLeft() => walk(chain, hop(chain, at), budget_spend(b))
        | BudgetExhausted() => @(WalkExhausted(), 0)

fun reached(e: WalkEnd): int =
    case+ e of
    | WalkReachedEnd() => 1
    | WalkExhausted() => 0

(* A walk from offset 0 with steps of budget: 1 when it reached the end mark, and the steps left. *)
fun check_walk{n:nat}(
    name: string,
    chain: Chain,
    steps: int(n),
    want_end: int,
    want_left: int
): Errors(2) = let
    val @(e, left) = walk(chain, 0, budget_make(steps))
in
    expect(name, reached(e), want_end) + expect(name, left, want_left)
end

(* The chain that ends takes 4 steps (0 -> 1 -> 2 -> 3 -> end). *)
fun walks(): Errors(8) =
    check_walk("ends_with_spare", ChainEnds(), 10, 1, 6)
        + check_walk("ends_exactly", ChainEnds(), 4, 1, 0)
        + check_walk("ends_too_long", ChainEnds(), 3, 0, 0)
        + check_walk("loops", ChainLoops(), 10, 0, 0)

fun primitives(): Errors(3) = let
    val empty = budget_make(0)
    val three = budget_make(3)
    val is_empty = (
        case+ budget_check(empty) of
        | BudgetLeft() => 0
        | BudgetExhausted() => 1
    ): int
    val is_left = (
        case+ budget_check(three) of
        | BudgetLeft() => 1
        | BudgetExhausted() => 0
    ): int
in
    expect("zero_exhausted", is_empty, 1)
        + expect("three_left", is_left, 1)
        + expect("spend_one", budget_left(budget_spend(three)), 2)
end

implement main0() = println!("event=budget_contracts errors=", walks() + primitives())
