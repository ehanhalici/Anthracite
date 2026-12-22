staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_scalar.sats"

(* One entry of the case map: a scalar and the scalar it folds to. *)
typedef CaseRow = @{
    scalar = UnicodeScalar,
    folded = UnicodeScalar
}

(* A validated case-fold table: its e entries, sorted by scalar. The bytes were checked once at
   load (literal_case_open), so an entry is read as scalars and tests nothing. *)
datavtype LiteralTable =
    {l:addr}{e:nat | e <= SZ_MAX} LiteralTable of (arrayptr(CaseRow, l, e), int(e))

(* Consumes the bytes; None_vt when the data is corrupt (they are released). *)
fun literal_case_open(table: Buf):<1> Option_vt(LiteralTable)
fun literal_case_free(table: LiteralTable):<1> void
(* The folded scalar of a scalar, or the scalar itself when the table has no entry. *)
fun literal_case_lookup{l:addr}{e:nat | e <= SZ_MAX}(
    rows: !arrayptr(CaseRow, l, e),
    count: int(e),
    scalar: UnicodeScalar
):<1> UnicodeScalar
fun literal_fold(
    table: !LiteralTable,
    source: !Buf,
    text: &Buf >> _,
    starts: &Buf >> _,
    ends: &Buf >> _
):<1> void
