(* Caret follow: after a keyboard caret motion or a text edit (doc_request_follow) the frame
   scrolls the least amount that brings the caret's visual row fully into the pane. The row is
   read from the laid-out rows (visual_caret_row: line y, top pad, row ordinal), never
   recomputed. A view that does not move costs one row lookup: no layout, no shaping. *)

(* The view a document frame shows: its top and the laid-out document height. *)
typedef FollowView = @{
    top = DocPx,
    height = DocPx
}

(* Where [row.y, row.y + row.height) is against the view [top, top + ph): inside, or past its
   top or bottom edge. *)
datatype FollowEdge =
    | EdgeInside
    | EdgeTop
    | EdgeBottom

fn follow_edge(top: DocViewY, ph: PxNat, row: VisualRowSpan):<> FollowEdge =
    if row.y < top then
        EdgeTop
    else if row.y + llint_of_int(row.height) > top + llint_of_int(ph) then
        EdgeBottom
    else
        EdgeInside

(* The least move that shows the row: on the edge it was past (a row taller than the pane
   shows its top). *)
fn edge_top(edge: FollowEdge, top: DocViewY, ph: PxNat, row: VisualRowSpan):<> DocViewY =
    case+ edge of
    | EdgeInside() => top
    | EdgeTop() => row.y
    | EdgeBottom() => let
            val bottom = row.y + llint_of_int(row.height) - llint_of_int(ph)
        in
            if row.y < bottom then row.y else bottom
        end

(* top inside the scroll range of a document height high. *)
fn follow_clamp(top: DocViewY, height: DocPx, lh: PxSumNat):<> DocPx = let
    val most = height - llint_of_int(lh)
in
    (* clamp: a view above the document top shows the top; a document shorter than one line has no
       scroll range *)
    if top <= 0LL then 0LL else if most <= 0LL then 0LL else if top < most then top else most
end

(* The work scope of a view whose top is `top`, anchored on `line` (embed_work.hats): the
   band is laid out around it, and shaped heights move the line and the view together. *)
fn follow_scope{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    scope: EmbedWorkScope,
    line: int,
    top: DocPx
):<1> EmbedWorkScope = let
    var near: EmbedWorkScope = scope
    val () = near.anchorLine := line
    val () = near.scroll := top - doc_line_top(d, doc_line_ix(d, line))
in
    near
end

(* The caret row left the view past `edge`: lay out the band of the view the follow chose (rows
   not shaped yet are shaped now, embeds and images there are bound), then put the settled row
   on that edge, so the frame shows the caret where it stays: no second jump on the next frame.
   (A placeholder caret line is one row at the line's y; shaped, the caret may sit rows lower.) *)
fn follow_settled{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    c: &Cache >> _,
    vault: !Buf,
    lh: PxSumNat,
    width: PxNat,
    mode: ViewMode,
    ph: PxNat,
    scope: EmbedWorkScope,
    edge: FollowEdge,
    row: VisualRowSpan,
    top: DocPx
):<1> FollowView = let
    val near = follow_scope(d, scope, row.line, top)
    val () = work_set_scope(c, near)
    val height = prepare_document_layout(f, d, c, r, vault, lh, width, mode)
    val settled = visual_caret_row(d)
    val shown = work_top(d, near)
    val wanted =
        if settled.found then
            edge_top(edge, shown, ph, settled)
        else
            shown
    val final = follow_clamp(wanted, height, lh)
    val () = work_set_scope(c, follow_scope(d, scope, row.line, final))
in
    @{top = final, height = height}
end

fn follow_row{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    c: &Cache >> _,
    vault: !Buf,
    lh: PxSumNat,
    width: PxNat,
    mode: ViewMode,
    ph: PxNat,
    scope: EmbedWorkScope,
    view: FollowView,
    row: VisualRowSpan
):<1> FollowView = let
    val edge = follow_edge(view.top, ph, row)
    val top = follow_clamp(edge_top(edge, view.top, ph, row), view.height, lh)
in
    if top = view.top then
        view
    else
        follow_settled(f, r, d, c, vault, lh, width, mode, ph, scope, edge, row, top)
end

(* An image or embed in view whose size the shell has not answered yet lays out at an
   estimate: the follow is asked again for the frame drawn with the answer. *)
fn follow_answered{nD1,tD1:nat}(d: !DocOf(nD1, tD1), c: &Cache >> _):<!ntm,!wrt> void =
    if cache_memo_unanswered(c) then
        doc_request_follow(d)
    else
        ()

(* The view after the pending follow of d (none: `view` unchanged). Only the edit view shows
   a caret; the read view drops the request. *)
fn follow_view{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    c: &Cache >> _,
    vault: !Buf,
    lh: PxSumNat,
    width: PxNat,
    mode: ViewMode,
    ph: PxNat,
    scope: EmbedWorkScope,
    view: FollowView
):<1> FollowView =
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
