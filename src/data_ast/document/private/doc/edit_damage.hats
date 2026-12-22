(* Text edits record the lines they changed, so the next layout can re-lay out only those
   (layout_edited in layout_engine.dats) instead of the whole document. An edit qualifies when
   it keeps the line count, the node count and the folded lines: then every other line keeps
   its text, the nodes that start on it and its visibility, and every node outside the parsed
   span keeps its index (its layout record still belongs to it). Anything else that bumps the
   version records nothing, which breaks the run and forces a full layout. *)

(* The folded lines before an edit: a copy of the hidden-line table. *)
fun edit_hidden_copy{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> Buf =
    case+ d of
    | @DOC(s) => let
            val copy = buf_clone(s.hidden, 0)
        in
            fold@(d);
            copy
        end

fun edit_hidden_kept{nD1,tD1:nat}(d: !DocOf(nD1, tD1), before: !Buf):<1> bool =
    case+ d of
    | @DOC(s) => let
            val n = buf_len(s.hidden)
            val same = ieq(n, buf_len(before)) andalso buf_range_eq(s.hidden, 0, before, 0, n)
        in
            fold@(d);
            same
        end

(* The lines of the span the last parse covered. Every node outside it was copied unchanged: the
   reparse starts one top-level block before the edit (step_back_top, for setext underlines) and
   stops at a top-level block boundary, so no node reaches across either end of the span. *)
fun edit_parsed_lines{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> @(DocLine, DocLine) = let
    prval () = doc_bounds(d)
    val from = doc_span_from(d)
    (* clamp: the parsed span ends inside the text; no line starts past its end, so an end cut
       there names the same line *)
    val finish = min(arith_add(from, doc_span(d)), doc_text_len(d))
in
    @(doc_line_of(d, from), doc_line_of(d, finish))
end

(* The edit made version ver of ver - 1: it extends the run that ended at ver - 1, or starts one. *)
fun edit_record{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    first: DocLine,
    last: DocLine,
    kept: bool
):<1> void =
    case+ d of
    | @DOC(s) => let
            val previous = arith_sub(s.ver, 1)
            val () =
                if ige(s.edit_base, 0) andalso ieq(s.edit_ver, previous) then (
                    s.edit_first := min(s.edit_first, first);
                    s.edit_last := max(s.edit_last, last);
                    s.edit_whole := s.edit_whole orelse not(kept)
                ) else (
                    s.edit_base := previous;
                    s.edit_first := first;
                    s.edit_last := last;
                    s.edit_whole := not(kept)
                )
            val () = s.edit_ver := s.ver
        in
            fold@(d)
        end

(* After the reparse and the foldability of an edit: lines0 / nodes0 / hidden0 are the line
   count, node count and folded lines from before it. *)
fun edit_note{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    lines0: Nat,
    nodes0: Nat,
    hidden0: Buf
):<1> void = let
    val kept =
        ieq(lines0, d_nlines(d))
            andalso ieq(nodes0, doc_node_count(d))
            andalso edit_hidden_kept(d, hidden0)
    val () = buf_free(hidden0)
    val @(first, last) = edit_parsed_lines(d)
in
    edit_record(d, first, last, kept)
end

implement doc_layout_edited(d) =
    case+ d of
    | @DOC(s) => let
            val base = s.edit_base
            val first = s.edit_first
            val last = s.edit_last
            val edited = (
                if base >= 0 then
                    if ieq(s.edit_ver, s.ver) andalso not(s.edit_whole) andalso s.edit_visual then
                        @{found = true, base = base, first = first, last = last}
                    else
                        @{found = false, base = base, first = first, last = last}
                else
                    @{found = false, base = base, first = first, last = last}
            ): DocLayoutEdited
        in
            fold@(d);
            edited
        end
