(* Caret follow: after a keyboard caret motion or a text edit (doc_request_follow) the frame
   scrolls the least amount that brings the caret's visual row fully into the pane. The row is
   read from the laid-out rows (visual_caret_row: line y, top pad, row ordinal), never
   recomputed. A view that does not move costs one row lookup: no layout, no shaping. *)

(* The view a document frame shows: its top and the laid-out document height. *)
typedef FollowView = @{
    top = int,
    height = int
}

(* Where [row.y, row.y + row.height) is against the view [top, top + ph): inside, or past its
   top or bottom edge. *)
datatype FollowEdge =
    | EdgeInside
    | EdgeTop
    | EdgeBottom

fun follow_edge(top: int, ph: int, row: VisualRowSpan): FollowEdge =
    if row.y < llint_of_any_int(top) then
        EdgeTop
    else if row.y + llint_of_int(row.height) > llint_of_any_int(top) + llint_of_any_int(ph) then
        EdgeBottom
    else
        EdgeInside

(* The least move that shows the row: on the edge it was past (a row taller than the pane
   shows its top). *)
fun edge_top(edge: FollowEdge, top: int, ph: int, row: VisualRowSpan): DocYD =
    case+ edge of
    | EdgeInside() => llint_of_any_int(top)
    | EdgeTop() => row.y
    | EdgeBottom() => let
            val bottom = row.y + llint_of_int(row.height) - llint_of_any_int(ph)
        in
            if row.y < bottom then row.y else bottom
        end

(* The scroll range of the drawn document, as draw_document_scrolled_ex clamps it. *)
fun follow_clamp(top: DocYD, height: int, lh: PxSumNat): int = let
    val most = llint_of_any_int(height) - llint_of_int(lh)
in
    (* clamp: a view above the document top shows the top; a document shorter than one line has no
       scroll range *)
    if top <= 0LL then
        0
    else if most <= 0LL then
        0
    else if top < most then
        int_of_llint(top)
    else
        int_of_llint(most)
end

(* The work scope of a view whose top is `top`, anchored on `line` (embed_work.hats): the
   band is laid out around it, and shaped heights move the line and the view together. *)
fun follow_scope{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    scope: EmbedWorkScope,
    line: int,
    top: int
): EmbedWorkScope = let
    var near: EmbedWorkScope = scope
    val () = near.anchorLine := line
    val () = near.scroll := isub(top, doc_line_y(d, line))
in
    near
end

(* The caret row left the view past `edge`: lay out the band of the view the follow chose (rows
   not shaped yet are shaped now, embeds and images there are bound), then put the settled row
   on that edge, so the frame shows the caret where it stays: no second jump on the next frame.
   (A placeholder caret line is one row at the line's y; shaped, the caret may sit rows lower.) *)
fun follow_settled{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    c: &Cache >> _,
    vault: !Buf,
    lh: PxSumNat,
    width: PxNat,
    mode: ViewMode,
    ph: int,
    scope: EmbedWorkScope,
    edge: FollowEdge,
    row: VisualRowSpan,
    top: int
): FollowView = let
    val near = follow_scope(d, scope, row.line, top)
    val () = work_set_scope(c, near)
    val height = prepare_document_layout(f, d, c, r, vault, lh, width, mode)
    val settled = visual_caret_row(d)
    val shown = work_top(d, near)
    val wanted =
        if settled.found then
            edge_top(edge, shown, ph, settled)
        else
            llint_of_any_int(shown)
    val final = follow_clamp(wanted, height, lh)
    val () = work_set_scope(c, follow_scope(d, scope, row.line, final))
in
    @{top = final, height = height}
end

fun follow_row{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    c: &Cache >> _,
    vault: !Buf,
    lh: PxSumNat,
    width: PxNat,
    mode: ViewMode,
    ph: int,
    scope: EmbedWorkScope,
    view: FollowView,
    row: VisualRowSpan
): FollowView = let
    val edge = follow_edge(view.top, ph, row)
    val top = follow_clamp(edge_top(edge, view.top, ph, row), view.height, lh)
in
    if ieq(top, view.top) then
        view
    else
        follow_settled(f, r, d, c, vault, lh, width, mode, ph, scope, edge, row, top)
end

(* An image or embed in view whose size the shell has not answered yet lays out at an
   estimate: the follow is asked again for the frame drawn with the answer. *)
fun follow_answered{nD1,tD1:nat}(d: !DocOf(nD1, tD1), c: &Cache >> _): void =
    if cache_memo_unanswered(c) then
        doc_request_follow(d)
    else
        ()

(* The view after the pending follow of d (none: `view` unchanged). Only the edit view shows
   a caret; the read view drops the request. *)
fun follow_view{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    c: &Cache >> _,
    vault: !Buf,
    lh: PxSumNat,
    width: PxNat,
    mode: ViewMode,
    ph: int,
    scope: EmbedWorkScope,
    view: FollowView
): FollowView =
    if not(doc_take_follow(d)) orelse not(is_view_edit(mode)) then
        view
    else let
        val row = visual_caret_row(d)
        val shown =
            if row.found then
                follow_row(f, r, d, c, vault, lh, width, mode, ph, scope, view, row)
            else
                view
        val () = follow_answered(d, c)
    in
        shown
    end
