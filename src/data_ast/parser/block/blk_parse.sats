#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "foundation/instant.sats"
staload "foundation/arith.sats"

(* The length change of an edit: new bytes minus removed bytes, both at most a text length. *)
typedef EditDelta = [dl:int | ~DOC_TEXT_MAX <= dl; dl <= DOC_TEXT_MAX] int(dl)

(* A position moved by such a change, before it is known to be one of a text. *)
typedef EditPos = [p:int | ~DOC_TEXT_MAX <= p; p <= 2 * DOC_TEXT_MAX] int(p)

(* Every position below is a static index: a line start ls <= t, a range p <= e <= t. *)
fun line_end{n,t,ls:nat | ls <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    ls: int(ls)
):<1> [le:nat | ls <= le; le <= t] int(le)

(* The width of an indent in columns, counted up to 4. *)
typedef IndentCols = [c:nat | c <= 4] int(c)

(* The first byte after the indent of [p, le), p <= q <= le; cols is its width in columns, capped at
   4 (callers only ask whether it is at most 3). *)
fun indent_cols{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e),
    cols: &IndentCols >> _
):<1> [q:nat | p <= q; q <= e] int(q)
fun is_blank{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
):<1> bool

fun ast_parse_all{t:nat}(d: &DocText(t) >> DocText(t)):<1> void

(* The nodes after an edit of the text: its newlen new bytes at `at` lie in the text and replaced
   oldlen bytes. *)
fun ast_reparse_v2{t:nat}{a,o,w:nat | a + w <= t; o <= SZ_MAX}(
    d: &DocText(t) >> DocText(t),
    at: int(a),
    oldlen: int(o),
    newlen: int(w)
):<1> void
