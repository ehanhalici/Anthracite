#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "foundation/instant.sats"

(* The length change of an edit: new bytes minus removed bytes, both at most a text length. *)
typedef EditDelta = [dl:int | ~DOC_TEXT_MAX <= dl; dl <= DOC_TEXT_MAX] int(dl)

(* Every position below is a static index: a line start ls <= t, a range p <= e <= t. *)
fun line_end{n,t,ls:nat | ls <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    ls: int(ls)
): [le:nat | ls <= le; le <= t] int(le)
fun line_next{n,t,ls:nat | ls <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    ls: int(ls)
): [q:nat | ls <= q; q <= t] int(q)
(* The first byte after the indent of [p, le), p <= q <= le; cols is its width in columns, capped at
   4 (callers only ask whether it is at most 3). *)
fun indent_cols{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e),
    cols: &int >> _
): [q:nat | p <= q; q <= e] int(q)
fun is_blank{n,t,p,e:nat | p <= e; e <= t; t <= DOC_TEXT_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    le: int(e)
): bool

(* Parse from the line containing position from (a natural number: the caller
   parses it once) against the resync table of nres entries. Returns the
   position the parse stopped at (the text length, or the line a resync hit or
   a failed parse stopped on); when from lies beyond the text, the parse is
   rejected (PARSE_TEXT_RANGE, logged) and from is returned unchanged.
   matched_old is ~1 when no old node matched. *)
fun blk_parse_until{t,f,n:nat | n <= DOC_NODE_MAX}(
    d: &DocText(t) >> DocText(t),
    from: int(f),
    resync: &Buf >> _,
    nres: int(n),
    delta: EditDelta,
    minpos: int,
    stk: &Buf >> _,
    matched_old: &NodeRef >> _
): [q:nat | f <= q] int(q)

fun ast_parse_all{t:nat}(d: &DocText(t) >> DocText(t)): void

fun ast_reparse_v2{t:nat}(
    clock: Clock,
    d: &DocText(t) >> DocText(t),
    at: int,
    oldlen: int,
    newlen: int
): void
