(* Airlock: the single trusted boundary where dynamic integers enter the
   statically indexed core. The declared type is the proof obligation;
   airlock.cats checks the value at run time so the claim holds whenever the
   program continues. Keep this file the only place that crosses the boundary. *)

%{#
#include "airlock.cats"
%}

fun airlock_nat(n: int): [m:nat] int(m) = "mac#anth_airlock_nat"
fun airlock_pos(n: int): [m:pos] int(m) = "mac#anth_airlock_pos"
fun airlock_below {n:nat} (i: int, cap: int(n)): [k:nat | k < n] int(k) = "mac#anth_airlock_below"
fun airlock_word {n:nat} (i: int, cap: int(n)): [k:nat | 4*k+4 <= n] int(k) = "mac#anth_airlock_word"

(* Span bridge: the remaining step count of a bounded loop, hi - lo.
   Callers must guard lo < hi (or lo <= hi) before the call; the run-time
   check in airlock.cats enforces order and representability in signed int. *)
fun airlock_span(lo: int, hi: int): [r:nat] int(r) = "mac#anth_airlock_span"
(* Postiats 0.4.2 declares llint -> int but omits its C implementation.
   Only numeric representation crosses here; overflow policy stays in ATS. *)
fun airlock_i32(value: llint): int = "mac#anth_airlock_i32"
fun recursion_fuel_abort(): void = "mac#anth_die_void"

(* Termination primitives: the only declarations bound to anth_die_* (ATS008).
   Each one prints event=recursion_fuel status=failed and calls abort(), so it
   never returns; a result type is only what the call site needs to type-check.
   Exhausted-budget helpers are ordinary ATS functions over these. *)
fun anth_die_void(): void = "mac#anth_die_void"
fun anth_die_int(): int = "mac#anth_die_int"
fun anth_die_bool(): bool = "mac#anth_die_bool"
fun anth_die_dbl(): double = "mac#anth_die_dbl"
fun anth_die_box{a:vtype}(): a = "mac#anth_die_box"
(* Releases a linear value on the abort path: the process ends right after. *)
fun anth_die_drop{a:vt@ype}(x: a): void = "mac#anth_die_void"

(* Index lift without a run-time check: [i:int] int(i) carries no fact about
   the value, so callers must still test every bound they rely on (ATS004). *)
fun airlock_int(x: int): [i:int] int(i) = "mac#anth_airlock_int"
fun airlock_int0 {i:int} (x: int(i)): int = "mac#anth_airlock_int"
fun airlock_string(s: string): [n:nat] string(n) = "mac#anth_airlock_int"

(* Recursion fuel. Every self-recursive function spends one unit per call.
   2^28 is an explicit safety budget, not an input-size proof. Running out aborts the
   process through recursion_fuel_available instead of returning partial data.
   This is not a semantic loop length: natural countdowns may end at zero. *)
macdef MAX_REC_FUEL = 268435456
