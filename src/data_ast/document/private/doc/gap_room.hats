(* A line or node past the records a layout table holds: not stored, reported once a layout. *)
fun layout_beyond{n,t:nat}(d: !DocOf(n, t), field: string):<!ntm,!wrt> void =
    case+ d of
    | @DOC(s) => let
            val () =
                if layout_refuse(s.lay) then
                    work_reports_add(s.reports, ReportLayoutBeyond(field))
                else
                    ()
        in
            fold@(d)
        end

implement doc_line_start(d, i) =
    case+ d of
    | @DOC(s) => let
            val v = lines_start(s.lines, i)
        in
            fold@(d);
            v
        end

implement doc_layout_store_line_px(d, line, y, step) =
    if line < LAYOUT_RECORDS_LIMIT then (
        case+ d of
        | @DOC(s) => let
                val () = layout_line_store(s.lay, line, y, step)
            in
                fold@(d)
            end
    ) else
        layout_beyond(d, "line_index")

implement doc_line_top(d, i) =
    case+ d of
    | @DOC(s) => let
            val v = (
                if i < lines_count(s.lines) then
                    layout_record_top(s.lay, i)
                else
                    0LL
            ): DocPx
        in
            fold@(d);
            v
        end

implement doc_line_extent(d, i) =
    case+ d of
    | @DOC(s) => let
            val v = (
                if i < lines_count(s.lines) then
                    layout_record_extent(s.lay, i)
                else
                    0LL
            ): DocPx
        in
            fold@(d);
            v
        end

fun rebuild_lines{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void =
    case+ d of
    | @DOC(s) => let
            val () = lines_of_text(s.lines, s.gap)
        in
            fold@(d)
        end

implement doc_line_of(d, off) =
    case+ d of
    | @DOC(s) => let
            val line = lines_holding(s.lines, off)
        in
            fold@(d);
            line
        end

fn lines_from{n,c:nat | n <= DOC_LINE_MAX}(
    lines: !LineTableOf(n, c),
    line: DocLine,
    off: Sz
):<!ntm> DocLine = let
    val n = lines_count(lines)
in
    if n <= 1 then
        0
    else if off = 0 then
        0
    else if line >= n then
        lines_holding(lines, off)
    else if lines_start(lines, line) > off then
        lines_holding(lines, off)
    else
        lines_walk_to(lines, n, line, off)
end

implement doc_line_from(d, line, off) =
    case+ d of
    | @DOC(s) => let
            val at = lines_from(s.lines, line, off)
        in
            fold@(d);
            at
        end
