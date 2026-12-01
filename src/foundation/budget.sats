(* The work budget for hostile input: the one place a walk over outside data bounds its
   steps when the data gives no measure of its own (a chain of offsets that may loop, a nesting
   the format does not limit). Everywhere else a loop descends on a real measure (.<n>.).

   Budget(n) holds n steps. It is one unboxed int (a flat record, no closure, no allocation),
   so a budgeted step costs one compare. Its index is the termination metric of the walk.

   Spending needs n > 0 in the type: budget_spend does not type-check on a budget that may be
   empty. A walk asks budget_check first; the two constructors carry the fact (BudgetLeft:
   n > 0, BudgetExhausted: n = 0), and the exhausted case is answered with a typed rejection
   of the walk's own (a reason it returns), never with the value it had reached so far.

   The functions are templates: a unit that uses them staloads this file and
   `staload _ = "foundation/budget.dats"`. *)

typedef Budget(n:int) = @{
    budget_steps = int(n)
}

datatype BudgetCheck(int) =
    | {n:pos} BudgetLeft(n) of ()
    | BudgetExhausted(0) of ()

(* A budget of n steps; n is a named constant of the walk (GLYPH_WORK_BUDGET, ...). *)
fun{} budget_make{n:nat}(n: int(n)):<> Budget(n)

(* The steps left. *)
fun{} budget_left{n:nat}(b: Budget(n)):<> int(n)

(* Whether a step may still be spent: BudgetLeft states n > 0. *)
fun{} budget_check{n:nat}(b: Budget(n)):<> BudgetCheck(n)

(* One step spent; only a budget proven non-empty can spend. *)
fun{} budget_spend{n:pos}(b: Budget(n)):<> Budget(n - 1)
