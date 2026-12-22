implement fold_has(d, off) =
    case+ d of
    | @DOC(s) => let
            val () = buf_index_var(s.folds)
            val m = bufn_len(s.folds)
            val r = folds_has_at(s.folds, m, 0, off)
            val () = buf_unindex_var(s.folds)
        in
            fold@(d);
            r
        end

(* Append one fold offset. Entry k lives at word k (byte 4k), so the word index
   is len/4; the table is grown to hold it (no-op when it already does) and the
   store is proven. *)
fun fold_put{c,k:nat | 4 * k <= SZ_MAX}(
    folds: &BufN(c) >> BufN(c2),
    k: int(k),
    off: DocPos
):<1> #[c2:nat] void = let
    val () = bufn_reserve(folds, 4 * k + 4)
in
    bufn_set32(folds, k, off)
end

implement fold_add(d, off) =
    if fold_has(d, off) then
        ()
    else
        case+ d of
        | @DOC(s) => let
                val () = buf_index_var(s.folds)
                val [k:int] k = bufn_len(s.folds)
                val () = fold_put(s.folds, k / 4, off)
                val () = bufn_reserve(s.folds, k + 4)
                val () = bufn_set_len(s.folds, k + 4)
                val () = buf_unindex_var(s.folds)
            in
                fold@(d)
            end

(* The regions leave the document (doc_put_regions brings them back): an empty table stays. *)
fun doc_take_regions{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> FoldTable =
    case+ d of
    | @DOC(s) => let
            val b = s.regions
            val () = s.regions := fold_table_make(0)
        in
            fold@(d);
            b
        end

fun doc_put_regions{nD1,tD1:nat}(d: !DocOf(nD1, tD1), b: FoldTable):<1> void =
    case+ d of
    | @DOC(s) => let
            val () = fold_table_free(s.regions)
            val () = s.regions := b
        in
            fold@(d)
        end

fun doc_take_hidden{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> Buf =
    case+ d of
    | @DOC(s) => let
            val b = s.hidden
            val () = s.hidden := buf_make(DOC_TAKE_HIDDEN_BUFFER_INITIAL_BYTES)
        in
            fold@(d);
            b
        end

fun doc_put_hidden{nD1,tD1:nat}(d: !DocOf(nD1, tD1), b: Buf):<1> void =
    case+ d of
    | @DOC(s) => let
            val () = buf_free(s.hidden)
            val () = s.hidden := b
        in
            fold@(d)
        end

(* The hidden flag of a line is 0 or 1; any other byte value is reported and read as 0
   (not hidden). *)
fun hidden_flag{v:nat | v < 256}(k: int(v)):<1> [h:nat | h <= 1] int(h) =
    if k = 1 then
        1
    else if k = 0 then
        0
    else let
        val () = println!("event=line_hidden status=rejected reason=not_a_flag value=", k)
    in
        0
    end

implement doc_is_line_hidden(d, line) =
    case+ d of
    | @DOC(s) => let
            val l = int_of_llint(llint_of_any_int(line))
            val h = hidden_flag(fold_region_line_hidden(s.hidden, l))
        in
            fold@(d);
            h
        end

(* The fold region the line owns, or None when it owns none. *)
fun doc_region_on_line{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: DocLine):<1> Option_vt(DocRegion) =
    case+ d of
    | @DOC(s) => let
            val i = fold_region_of_line(s.regions, line)
        in
            if i >= 0 then let
                val row = fold_region_at(s.regions, i)
            in
                fold@(d);
                Some_vt(row)
            end else
                (fold@(d); None_vt())
        end

implement doc_region_count(d) =
    case+ d of
    | @DOC(s) => let
            val n = fold_region_count(s.regions)
        in
            fold@(d);
            n
        end

fun d_folds_clear{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void =
    case+ d of
    | @DOC(s) => let
            val () = buf_clear(s.folds)
        in
            fold@(d)
        end

implement fold_del(d, off) =
    case+ d of
    | @DOC(s) => let
            val () = buf_index_var(s.folds)
            val () = folds_del_open(s.folds, off)
            val () = buf_unindex_var(s.folds)
        in
            fold@(d)
        end

fun fold_shift{nD1,tD1:nat}(d: !DocOf(nD1, tD1), at: Sz, delta: DocDelta):<1> void =
    case+ d of
    | @DOC(s) => let
            val () = buf_index_var(s.folds)
            val m = bufn_len(s.folds)
            val () = folds_shift_at(s.folds, m, 0, at, delta)
            val () = buf_unindex_var(s.folds)
        in
            fold@(d)
        end
