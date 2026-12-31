(* ---- The ends of a selection, for a finger to move -------------------------------------- *)

(* Where the page that has the focus is drawn, in the window w wide. *)
typedef FocusedPage = @{
    idx = TabIx,
    ox = PxSumNat,
    half = Px,
    oy = WindowH,
    lh = PxSumNat
}

fun focused_page(s: &App_record, f: !Font, r: !Rend, w: PxPos): FocusedPage = let
    val () = font_set_px(f, s.doc_fontpx)
    val sidew = side_open_w(s)
    val pw0 = arith_sub(w, sidew)
    val half = pane_half(s.split, pw0)
    val ox = (
        if is_on(s.focus) then
            arith_add(sidew, half)
        else
            sidew
    ): PxSumNat
    val idx = pane_of(s.focus, s.active, s.righti)
    val lh = font_line_h(f)
    val top = page_top_y_of(s)
    val look = page_look_of(s)
    val head = page_head_of(s)
    val oy = pane_content_top_y(f, r, s.tabs, idx, ox, half, top, lh, look, head)
in
    @{idx = idx, ox = ox, half = half, oy = oy, lh = lh}
end

#define END_SIZE 22
(* How far from the middle of an end a finger still takes it: 48 pixels wide. *)
#define END_REACH 24

(* The knob hangs below its row, the first end's left of the selection and the last one's right of it. *)
datatype EndSide =
    | EndFirst
    | EndLast

typedef Knob = @{
    x = Px,
    y = Px
}

fun px_near(v: Int): Px =
    if v > PX_MAX_VALUE then
        PX_MAX_VALUE
    else if v < ~PX_MAX_VALUE then
        ~PX_MAX_VALUE
    else
        v

fun knob_of(e: SelectionEnd, side: EndSide): Knob = let
    val x = px_near(e.x)
    val left = (
        case+ side of
        | EndFirst() => arith_sub(x, END_SIZE)
        | EndLast() => x
    ): Int
    val top = arith_add(px_near(e.y), e.row)
in
    (* clamp: an end far out of the window is not drawn and not touched *)
    @{x = px_near(left), y = px_near(top)}
end

fun page_selection_ends(s: &App_record >> _, f: !Font, r: !Rend, at: FocusedPage): SelectionEnds =
    tabs_selection_ends(f, r, s.tabs, at.idx, at.ox, at.oy, at.half, at.lh, s.scratch)

fun draw_knob(r: !Rend, k: Knob, side: EndSide): void = let
    val round = END_SIZE / 2
    val @(left, right) = (
        case+ side of
        | EndFirst() => @(round, 0)
        | EndLast() => @(0, round)
    ): @(WindowH, WindowH)
    val c = col_caret()
in
    rend_rrect_ex(r, k.x, k.y, END_SIZE, END_SIZE, left, right, round, round, c, c, 0, c, 0)
end

(* A knob whose row is out of the page is not drawn. *)
fun draw_end(r: !Rend, e: SelectionEnd, side: EndSide, at: FocusedPage, h: PxPos): void = let
    val k = knob_of(e, side)
in
    if k.y < at.oy then
        ()
    else if k.y > h then
        ()
    else
        draw_knob(r, k, side)
end

(* They are there while a finger points and the page shows its selection: it has the focus, and nothing of a narrow window
   lies on it. *)
fun ends_shown(s: &App_record): bool =
    if is_off(s.touch.seen) orelse is_off(s.editor_focused) then
        false
    else if is_on(s.narrow) andalso (is_on(s.list_open) orelse not(is_side_none(s.side))) then
        false
    else
        tabs_len(s.tabs) > 0

fun draw_selection_ends(f: !Font, r: !Rend, s: &App_record >> _, w: PxPos, h: PxPos): void =
    if not(ends_shown(s)) then
        ()
    else let
        val at = focused_page(s, f, r, w)
        val ends = page_selection_ends(s, f, r, at)
        val () = font_set_px(f, s.fontpx)
    in
        if ends.some then (
            draw_end(r, ends.first, EndFirst(), at, h);
            draw_end(r, ends.last, EndLast(), at, h)
        ) else
            ()
    end
