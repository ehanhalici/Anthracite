(* Tables kept in string constants (symbol_rows.hats, compose_rows.hats). A character holds six bits, its
   code mod 64, and a number is a few of them, the low bits first; so a table is a constant of the
   program that is not built when it starts, and its length is a fact the type checker knows. A
   table is kept in columns: its keys, in order, and beside them the values of each row. *)
#ifndef ANTHRACITE_WIN_TABLE_ROWS_HATS
#define ANTHRACITE_WIN_TABLE_ROWS_HATS

staload "mem.sats"
staload "os/cstr.sats"

fn digit{n:nat | n <= SZ_MAX}{i:nat | i < n}(column: string(n), i: int(i)):<> natLt(64) =
    str_byte(column, i) % 64

fn digits2{n:nat | n <= SZ_MAX}{i:nat | i + 2 <= n}(column: string(n), i: int(i)):<> natLt(4096) =
    digit(column, i) + 64 * digit(column, i + 1)

fn digits3{n:nat | n <= SZ_MAX}{i:nat | i + 3 <= n}(column: string(n), i: int(i)):<> natLt(262144) =
    digits2(column, i) + 4096 * digit(column, i + 2)

fn digits4{n:nat | n <= SZ_MAX}{i:nat | i + 4 <= n}(
    column: string(n),
    i: int(i)
):<> natLt(16777216) = digits2(column, i) + 4096 * digits2(column, i + 2)

fn digits5{n:nat | n <= SZ_MAX}{i:nat | i + 5 <= n}(
    column: string(n),
    i: int(i)
):<> natLt(1073741824) = digits3(column, i) + 262144 * digits2(column, i + 3)

(* The last of the rows [lo, hi) whose key is not above x, when those before lo are not above it and
   those from hi on are; ~1 when every key is above x. A key is five characters. *)
fun row_at_most{n:nat | n <= 100000}{lo,hi:nat | lo <= hi; hi <= n} .<hi-lo>. (
    keys: string(5 * n),
    x: Nat,
    lo: int(lo),
    hi: int(hi)
):<> [r:int | ~1 <= r; r < n] int(r) =
    if lo < hi then let
        val mid = lo + (hi - lo) / 2
    in
        if digits5(keys, 5 * mid) <= x then
            row_at_most{n}(keys, x, mid + 1, hi)
        else
            row_at_most{n}(keys, x, lo, mid)
    end else
        lo - 1

(* The row whose key is x, ~1 when there is none. *)
fn row_of{n:nat | n <= 100000}(
    keys: string(5 * n),
    n: int(n),
    x: Nat
):<> [r:int | ~1 <= r; r < n] int(r) = let
    val r = row_at_most{n}(keys, x, 0, n)
in
    if r < 0 then
        ~1
    else if digits5(keys, 5 * r) = x then
        r
    else
        ~1
end

#endif
