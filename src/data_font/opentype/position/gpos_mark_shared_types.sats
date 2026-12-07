staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"

(* The class count of a mark table: a uint16 the header rejects when it is 0. *)
typedef GposClasses = [c:int | 1 <= c; c <= 65535] int(c)

(* The mark array lies in the first m bytes of the image the table was parsed from (and in the
   first SZ_MAX bytes) and holds the count word and a records of 4 bytes after it; a is a uint16. *)
typedef GposMarkArrayOf(m:int,a:int) =
    [o,l:nat | o + l <= m; o + l <= SZ_MAX; a <= 65535; 2 + 4 * a <= l] OtSpanAt(o, l)

(* The target array (base, mark or ligature array) lies in the same image and holds its count word;
   g, its glyph count, is a uint16. *)
typedef GposTargetArrayOf(m:int,g:int) =
    [o,l:nat | o + l <= m; o + l <= SZ_MAX; g <= 65535; 2 <= l] OtSpanAt(o, l)

(* m = the bytes of the image the table was parsed from, a = glyph count of the mark coverage = rows
   of the mark anchor cache; g = glyph count of the target coverage = base/ligature rows. Both coverages are
   bound to the same first m bytes, so a query of them is a proven read of any image of at least m bytes. *)
typedef GposMarkInfoOf(m:int,a:int,g:int) = @{
    marks = OtCoverageBoundOf(m, a),
    targets = OtCoverageBoundOf(m, g),
    markArray = GposMarkArrayOf(m, a),
    targetArray = GposTargetArrayOf(m, g),
    classes = GposClasses,
    glyphs = Nat
}

typedef GposMarkInfo = [m,a,g:nat] GposMarkInfoOf(m, a, g)

(* The header parsed from the first m bytes of the image: its info carries that m. *)
datavtype GposMarkHeaderRead(m:int) =
    | {a,g:nat} MarkHeaderAccepted(m) of GposMarkInfoOf(m, a, g)
    | MarkHeaderRejected(m) of OtError
