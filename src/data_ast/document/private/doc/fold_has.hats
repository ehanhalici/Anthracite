implement fold_has(d, off) =
    case+ d of
    | @DOC(s) => let
            val held = fold_column_has(s.folds, off)
        in
            fold@(d);
            held
        end

fun fold_push{nD1,tD1:nat}{p:nat | p <= tD1}(d: !DocOf(nD1, tD1), place: int(p)):<1> void =
    case+ d of
    | @DOC(s) => let
            val () = fold_column_push(s.folds, place)
        in
            fold@(d)
        end

(* The offset of a line becomes a place of the text here: one past the text is no line of it, so it
   is reported and nothing is folded. *)
implement fold_add(d, off) =
    if off > doc_text_len(d) then
        stored_rejected("past_text", "fold_offset", off)
    else if fold_has(d, off) then
        ()
    else
        fold_push(d, off)

implement fold_del(d, off) =
    case+ d of
    | @DOC(s) => let
            val () = fold_column_drop(s.folds, off)
        in
            fold@(d)
        end

(* The folds leave the document: an edit moves them and puts them back with the new text. *)
fun folds_take{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> FoldColumn(tD1) =
    case+ d of
    | @DOC(s) => let
            val folds = s.folds
            val () = s.folds := FoldsNone()
        in
            fold@(d);
            folds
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
            val h = hidden_flag(fold_region_line_hidden(s.hidden, line))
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
