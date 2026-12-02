staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

fun ot_coverage_parse(b: !Buf, span: OtSpan, glyphs: int): OtCoverageRead
(* The same over the indexed image: a span proven inside it is parsed with no read check;
   a stored descriptor is bound to the image once per query (span and rows inside). *)
fun ot_coverage_parse_n{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    glyphs: int
): OtCoverageRead
fun ot_coverage_index_n{n:nat}(b: !BufN(n), coverage: OtCoverageInfo, glyph: int): OtIndexOf
fun ot_coverage_slot_n{n:nat}{t:nat}(
    b: !BufN(n),
    coverage: OtCoverageInfoOf(t),
    glyph: int
): OtSlotOf(t)
(* The descriptor bound to the first m bytes once, at ingestion: span and rows inside the image.
   None when it does not (the caller rejects with its own error). *)
fun ot_coverage_bind{m:nat}{t:nat}(
    m: int(m),
    coverage: OtCoverageInfoOf(t)
): Option_vt(OtCoverageBoundOf(m, t))
(* The coverage that is not there: no rows, so a query of it is a miss. *)
fun ot_coverage_vacant{m:nat}(): OtCoverageBoundOf(m, 0)
(* The slot of a bound coverage: typed [i | i < t] when found, as for the unbound slot. *)
fun ot_coverage_slot_bound{n,m:nat | m <= n}{t:nat}(
    b: !BufN(n),
    coverage: OtCoverageBoundOf(m, t),
    glyph: int
): OtSlotOf(t)
(* The lookup of a bound coverage: every probe is a proven read of an image of n >= m bytes. The
   glyph carries its index (the face for typed callers). *)
fun ot_coverage_index_bound_at{n,m:nat | m <= n}{g:int}(
    b: !BufN(n),
    coverage: OtCoverageBound(m),
    glyph: int(g)
): OtIndexOf
(* The same for a glyph that carries no index: it is lifted at the entry. *)
fun ot_coverage_index_bound{n,m:nat | m <= n}(
    b: !BufN(n),
    coverage: OtCoverageBound(m),
    glyph: int
): OtIndexOf
