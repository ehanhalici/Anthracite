#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "foundation/arith.sats"
staload "data_ast/document/doc.sats"

(* The case fold of the search: ASCII and the two-byte Latin, Greek and Cyrillic capitals to
   their small letters (dotted and dotless I to i); every other byte is kept. Each output byte
   is mapped (omap, one word each) to the source offset of the byte or pair it came from. *)

(* All of src (its length) folded. *)
fun fold_whole_buf(src: !Buf, dst: &Buf >> _, omap: &Buf >> _): void
(* The same over an owner indexed by its capacity; the range is proven. *)
fun fold_range_bufn{c,s,e:nat | s <= e; e <= c; c <= SZ_MAX}(
    src: !BufN(c),
    st: int(s),
    en: int(e),
    dst: &Buf >> _,
    omap: &Buf >> _
): void

(* A part [s, e) of the text: 0 <= s <= e <= t. *)
typedef DocSpan(t:int) = [s,e:nat | s <= e; e <= t] @(int(s), int(e))

(* The gate of a caller's range [st, en): the part of it inside the text. A start outside
   [0, t] or an end below the start is the empty span; an end past the text is cut at t. *)
fun doc_span{nD1,tD1:nat}(d: !DocOf(nD1, tD1), st: int, en: int): DocSpan(tD1)
fun fold_span_doc{nD1,tD1:nat}{s,e:nat | s <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e),
    dst: &Buf >> _,
    omap: &Buf >> _
): void
