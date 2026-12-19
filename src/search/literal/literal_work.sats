staload "mem.sats"
staload "foundation/arith.sats"

(* A validated case-fold table: header, count e and 2 words per entry fit the
   capacity t (checked once at load, by literal_case_open). *)
datavtype LiteralTable =
    {t,e:nat | 4 * (3 + 2 * e) <= t; t <= SZ_MAX} LiteralTable of (BufN(t), int(e))

(* Consumes the bytes; None_vt when the data is corrupt (they are released). *)
fun literal_case_open(table: Buf):<1> Option_vt(LiteralTable)
(* The folded scalar of a scalar, or the scalar itself when the table has no entry. *)
fn literal_case_lookup{t,e,c:nat | 4 * (3 + 2 * e) <= t; t <= SZ_MAX; c <= I32_MAX}(
    table: !BufN(t),
    count: int(e),
    scalar: int(c)
):<1> [r:nat | r <= I32_MAX] int(r)
fun literal_fold{t,e:nat | 4 * (3 + 2 * e) <= t; t <= SZ_MAX}(
    table: !BufN(t),
    count: int(e),
    source: !Buf,
    text: &Buf >> _,
    starts: &Buf >> _,
    ends: &Buf >> _
):<1> void
