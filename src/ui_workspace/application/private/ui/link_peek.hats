(* ---- The note a link names, shown while the pointer rests on the link -------------------

   In reading mode, when the pointer rests on a wiki link or a markdown link to a note of the
   vault for the tip delay (OptTipMs, the cut name's box waits the same), the note is shown in a
   box below the link (above it when the window ends first), clipped to a fixed size. A motion
   only starts the wait (no frame is drawn for it); the frame its end asks for looks for the
   link under the pointer. The box stays while the pointer is on the link or on the box. It
   closes when the pointer leaves both, on a press, a key or the wheel, and when the link is no
   longer where it was found (the page scrolled, another tab is shown). A link to a note that is
   not there shows a small box that says so; an outside address shows none. *)

(* The notes are read and nothing covers them: a preview may be looked for. *)
fun link_peek_screen(s: &App_record): bool =
    is_view_read(s.viewmode)
        andalso is_menu_none(s.menu)
        andalso is_prompt_none(s.prompt)
        andalso is_drag_none(s.drag)
        andalso is_off(s.vault_select)
        andalso not(merge_is_open(s))
        andalso is_off(s.settings_open)

(* The point is on the notes: right of the sidebar, below the tab bar and the title. *)
fun link_peek_over_notes(s: &App_record, x: int, y: int): bool =
    link_peek_screen(s) andalso ige(x, side_open_w(s)) andalso ige(y, s.doc_top_y)

fun peek_is_shown(p: LinkPeek): bool =
    case+ p.state of
    | PeekShown() => true
    | PeekWaiting() => false
    | PeekIdle() => false

fun peek_is_waiting(p: LinkPeek): bool =
    case+ p.state of
    | PeekWaiting() => true
    | PeekShown() => false
    | PeekIdle() => false

fun peek_box_drawn(p: LinkPeek): bool =
    case+ p.box.drawn of
    | PeekBox() => true
    | PeekNothing() => false

(* The point is on the box drawn last. *)
fun peek_on_box(p: LinkPeek, x: int, y: int): bool =
    peek_box_drawn(p)
        andalso ige(x, p.box.x)
        andalso ilt(x, arith_add(p.box.x, p.box.w))
        andalso ige(y, p.box.y)
        andalso ilt(y, arith_add(p.box.y, p.box.h))

(* The point is on the link: in its span on the row it was found on. Below the link the band
   reaches the box (whose top is row_hi); with the box above the link, from the box's bottom
   (row_lo) down, so the way from the link to its box never leaves both. *)
fun peek_on_link(p: LinkPeek, x: int, y: int): bool = let
    val above = peek_box_drawn(p) andalso ilt(p.box.y, p.at_y)
in
    ige(x, p.left)
        andalso ilt(x, p.right)
        andalso ilt(y, p.row_hi)
        andalso (if above then ige(y, p.row_lo) else ige(y, p.top))
end

fun peek_keeps(p: LinkPeek, x: int, y: int): bool =
    peek_on_link(p, x, y) orelse peek_on_box(p, x, y)

(* The pointer rests at (x, y) from now: the wait for the link under it starts again. *)
fun link_peek_wait(s: &App_record >> _, x: Px, y: Px): void = let
    val () = s.peek.state := PeekWaiting
    val () = s.peek.at_x := x
    val () = s.peek.at_y := y
in
    s.peek.due_ns := tip_due_at(s)
end

fun link_peek_dismiss(s: &App_record >> _): void = s.peek.state := PeekIdle

(* A motion to (x, y): a shown box stays while the point keeps it; on the notes the wait starts
   again, off them nothing is looked for. *)
fun link_peek_motion(s: &App_record >> _, x: Px, y: Px): void =
    if peek_is_shown(s.peek) andalso link_peek_screen(s) andalso peek_keeps(s.peek, x, y) then
        ()
    else if link_peek_over_notes(s, x, y) then
        link_peek_wait(s, x, y)
    else
        link_peek_dismiss(s)

(* A motion to (x, y) takes a shown box away: the frame must be drawn again without it. *)
fun link_peek_moved_off(s: &App_record, x: Px, y: Px): bool =
    peek_is_shown(s.peek) andalso not(link_peek_screen(s) andalso peek_keeps(s.peek, x, y))

(* When the wait ends (0 when nothing waits), and whether it has ended at now. *)
fun link_peek_due_at(s: &App_record): lint =
    if peek_is_waiting(s.peek) then
        s.peek.due_ns
    else
        0L

fun link_peek_due(s: &App_record, now: lint): bool =
    peek_is_waiting(s.peek) andalso now >= s.peek.due_ns

(* A press, a key or the wheel closes the box (app_event). *)
fun app_link_peek_dismiss(a: !App): void =
    case+ a of
    | @APP(s) => let
            val () = link_peek_dismiss(s)
        in
            fold@(a)
        end

(* ---- The link under a point ------------------------------------------------------ *)

typedef PeekPane = @{
    tab = int,
    ox = int,
    pw = int
}

(* The pane under x, as draw_editor_panes lays them out: its tab, left edge and width. *)
fun link_peek_pane(s: &App_record, w: PxPos, x: Px): PeekPane = let
    val sidew = side_open_w(s)
    val pw = max(1, arith_sub(w, sidew))
    val half = (if is_on(s.split) then arith_ndiv(pw, 2) else pw): PxNat
    val mid = arith_add(sidew, half)
in
    if is_on(s.split) andalso ige(x, mid) then
        @{tab = s.righti, ox = mid, pw = max(1, arith_sub(w, mid))}
    else
        @{tab = s.active, ox = sidew, pw = half}
end

fun link_spot_nothing(): LinkSpot = @{kind = LinkSpotNone, node = 0, left = 0, right = 0, top = 0}

(* The link under (x, y) in the document of the pane there; the font is at the document's
   size afterwards. *)
fun link_peek_find(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    w: PxPos,
    x: Px,
    y: PxSum,
    rel: &Buf >> _,
    anchor: &Buf >> _
): @(int, LinkSpot) = let
    val pane = link_peek_pane(s, w, x)
    val () = font_set_px(f, s.doc_fontpx)
    val lh = font_line_h(f)
    val top = doc_top_y_of(s)
    val oy = pane_content_top_y(f, r, s.tabs, pane.tab, pane.ox, pane.pw, top, lh)
    val spot =
        if ilt(y, oy) then
            link_spot_nothing()
        else
            tabs_link_spot(
                f,
                r,
                s.tabs,
                pane.tab,
                x,
                y,
                pane.ox,
                oy,
                pane.pw,
                lh,
                s.scratch,
                rel,
                anchor
            )
in
    @(pane.tab, spot)
end

fun link_spot_is_note(spot: LinkSpot): bool =
    case+ spot.kind of
    | LinkSpotNote() => true
    | LinkSpotNone() => false

(* The box of the shown link: below the band of rows around the point, or above it. *)
fun link_peek_paint(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    rel: !Buf,
    anchor: !Buf,
    w: PxPos,
    h: PxPos
): void = let
    val lh = font_line_h(f)
    val box = draw_link_peek(
        f,
        r,
        rel,
        anchor,
        s.peek.at_x,
        s.peek.row_hi,
        s.peek.row_lo,
        w,
        h,
        lh,
        s.vault,
        s.cache,
        s.scratch
    )
in
    s.peek.box := box
end

(* The wait is over: the link where the pointer rests, if there is one, is shown. *)
fun link_peek_open(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    rel: &Buf >> _,
    anchor: &Buf >> _,
    w: PxPos,
    h: PxPos
): void = let
    val x = s.peek.at_x
    val y = s.peek.at_y
    val @(tab, spot) = link_peek_find(f, r, s, w, x, y, rel, anchor)
    val lh = font_line_h(f)
in
    if link_spot_is_note(spot) then let
        val () = s.peek.state := PeekShown
        val () = s.peek.tab := tab
        val () = s.peek.node := spot.node
        val () = s.peek.left := spot.left
        val () = s.peek.right := spot.right
        val () = s.peek.top := spot.top
        val () = s.peek.row_lo := arith_sub(y, lh)
        val () = s.peek.row_hi := arith_add(y, lh)
        val () = s.peek.box := @{drawn = PeekNothing, x = 0, y = 0, w = 0, h = 0}
    in
        link_peek_paint(f, r, s, rel, anchor, w, h)
    end else
        link_peek_dismiss(s)
end

(* The shown link is looked for again where it was found: when it is still there the box is
   drawn, else (a scroll, another tab, another text) it closes. *)
fun link_peek_again(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    rel: &Buf >> _,
    anchor: &Buf >> _,
    w: PxPos,
    h: PxPos
): void = let
    val @(tab, spot) = link_peek_find(f, r, s, w, s.peek.at_x, s.peek.at_y, rel, anchor)
    val same =
        link_spot_is_note(spot)
            andalso ieq(tab, s.peek.tab)
            andalso ieq(spot.node, s.peek.node)
            andalso ieq(spot.left, s.peek.left)
            andalso ieq(spot.top, s.peek.top)
in
    if same then
        link_peek_paint(f, r, s, rel, anchor, w, h)
    else
        link_peek_dismiss(s)
end

(* What a frame does with the preview: look for the link (the wait is over) or draw it again. *)
datatype PeekStep =
      PeekOpen
    | PeekAgain

fun link_peek_draw(
    f: !Font,
    r: !Rend,
    s: &App_record >> _,
    w: PxPos,
    h: PxPos,
    step: PeekStep
): void = let
    var rel: Buf = buf_make(64)
    var anchor: Buf = buf_make(32)
    val () =
        case+ step of
        | PeekOpen() => link_peek_open(f, r, s, rel, anchor, w, h)
        | PeekAgain() => link_peek_again(f, r, s, rel, anchor, w, h)
    val () = buf_free(rel)
    val () = buf_free(anchor)
in
    font_set_px(f, s.fontpx)
end

(* The frame's preview: a wait that has ended looks for the link, a shown one is drawn. Idle
   (most frames) measures and allocates nothing. *)
fun draw_link_peek_frame(f: !Font, r: !Rend, s: &App_record >> _, w: PxPos, h: PxPos): void =
    if not(link_peek_screen(s)) then
        link_peek_dismiss(s)
    else
        case+ s.peek.state of
        | PeekIdle() => ()
        | PeekWaiting() =>
            if s.now >= s.peek.due_ns then
                link_peek_draw(f, r, s, w, h, PeekOpen)
            else
                ()
        | PeekShown() => link_peek_draw(f, r, s, w, h, PeekAgain)
