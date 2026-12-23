(* The start of line i, a word of the line table, as a position of the text: a word past the text
   is reported and read as its end. *)
fun line_pos{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: Nat):<1> [p:nat | p <= tD1] int(p) = let
    val t = doc_text_len(d)
    val s = doc_line_start(d, i)
in
    if s <= t then
        s
    else let
        val () = stored_rejected(d, "past_text", "line_start", s)
    in
        t
    end
end

(* Where line i of n ends, its line feed included: the start of the next one, or the end of the
   text. *)
fun line_finish{nD1,tD1:nat}{n,i:nat | i <= DOC_LINE_MAX}(
    d: !DocOf(nD1, tD1),
    n: int(n),
    i: int(i)
):<1> [p:nat | p <= tD1] int(p) = let
    val next = arith_add(i, 1)
in
    if next < n then
        line_pos(d, next)
    else
        doc_text_len(d)
end

(* The end of [from, e) without its last byte when that byte is b. *)
fun drop_last{nD1,tD1:nat}{s,e:nat | e <= tD1}(
    d: !DocOf(nD1, tD1),
    from: int(s),
    e: int(e),
    b: DocByte
):<1> [r:nat | r <= e] int(r) =
    if from < e then (
        if doc_byte_at(d, arith_sub(e, 1)) = b then
            arith_sub(e, 1)
        else
            e
    ) else
        e
