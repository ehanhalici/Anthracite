(* The row line * columns + column of a table the font lays out as a matrix, exact in 64 bits: the
   line is an int, the other two uint16 of the font. Whether the row is one of the rows a cache
   holds is asked once, by gpos_row_in; a row that is none is a miss. *)
stadef GPOS_ROW_MAX = 2147483648 * 65535 + 65535

fn gpos_row{t,c,v:int | I32_MIN <= t; t <= I32_MAX; 0 <= c; c <= 65535; 0 <= v; v <= 65535}(
    line: llint(t),
    columns: int(c),
    column: int(v)
):<> [r:int | ~GPOS_ROW_MAX <= r; r <= GPOS_ROW_MAX] llint(r) = let
    prval pf = mul_make{t,c}()
    prval () = arith_mul_bound_lemma{2147483648,65535}(pf)
in
    llint_add(llint_mul(line, g1int2int_int_llint(columns)), g1int2int_int_llint(column))
end

fn gpos_row_in{r:int}{n:nat}(row: llint(r), rows: int(n)):<> bool(0 <= r && r < n) =
    if row < 0LL then
        false
    else
        row < g1int2int_int_llint(rows)
