staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

fun ot_classdef_parse(b: !Buf, span: OtSpan, glyphs: int):<1> OtClassRead
(* Over the indexed image: a span proven inside it is parsed with no read check. *)
fun ot_classdef_parse_n{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    glyphs: int
):<1> OtClassRead
(* The class of a glyph: 0 for a glyph outside the table. A validated table never yields a
   value outside 0..65535; if one is seen it is logged and answered as class 0, never ~1.
   The stored descriptor is bound to the image once per query. *)
fun ot_classdef_value_n{n:nat}(
    b: !BufN(n),
    classes: OtClassInfo,
    glyph: int
):<1> [r:int | r >= 0; r <= 65535] int(r)
(* The descriptor bound to the first m bytes once, at ingestion: span inside the image, rows inside the
   span. None when it does not (the caller rejects with its own error). *)
fun ot_classdef_bind{m:nat}(m: int(m), classes: OtClassInfo):<!ntm> Option_vt(OtClassDefBoundOf(m))
(* The class definition that is not there: every glyph is in class 0. *)
fun ot_classdef_vacant{m:nat}(image: int(m)):<> OtClassDefBoundOf(m)
(* The class of a glyph of a bound definition: every probe is a proven read of an image of n >= m bytes.
   The glyph carries its index (the face for typed callers). *)
fun ot_classdef_value_bound_at{n,m:nat | m <= n}{g:int}(
    b: !BufN(n),
    classes: OtClassDefBoundOf(m),
    glyph: int(g)
):<1> [r:int | r >= 0; r <= 65535] int(r)
(* The same for a glyph that carries no index: it is lifted at the entry. *)
fun ot_classdef_value_bound{n,m:nat | m <= n}(
    b: !BufN(n),
    classes: OtClassDefBoundOf(m),
    glyph: int
):<1> [r:int | r >= 0; r <= 65535] int(r)
