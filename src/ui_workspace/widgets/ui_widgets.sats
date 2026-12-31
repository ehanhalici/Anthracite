staload "mem.sats"
staload "flag.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "data_font/resources/font.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "ui_workspace/common/ui_common.sats"

(* A width or a height a widget is drawn with. The windows lay out in their own ranges, the widest
   of them 40 * PX_MAX; a room that came out negative is a legal length, and draws nothing. *)
stadef UI_PX_MAX = 48 * PX_MAX
typedef UiLen = [v:int | ~UI_PX_MAX <= v; v <= UI_PX_MAX] int(v)
typedef UiLenNat = [v:nat | v <= UI_PX_MAX] int(v)
typedef UiLenPos = [v:pos | v <= UI_PX_MAX] int(v)

(* Where a widget starts from the left: the settings window places its buttons the farthest, up to
   five times its own width before its edge. *)
stadef UI_X_MAX = 64 * PX_MAX
typedef UiX = [v:int | ~UI_X_MAX <= v; v <= UI_X_MAX] int(v)
(* Where a widget starts from the top: a place in the window (WindowY), or a few pixels inside a
   widget that starts there. *)
typedef UiY = [v:int | ~UI_X_MAX - PX_MAX <= v; v <= UI_X_MAX + PX_MAX] int(v)

(* A place inside a widget: the widget's left edge and a width on. *)
stadef UI_IN_MAX = 113 * PX_MAX
typedef UiIn = [v:int | ~UI_IN_MAX <= v; v <= UI_IN_MAX] int(v)

(* The box [x, x + w) of a part of a widget ends inside the widget's reach. *)
stadef UI_BOX(x:int,w:int) =
    ~UI_IN_MAX <= x && x <= UI_IN_MAX && ~UI_PX_MAX <= w && w <= UI_PX_MAX && x + w <= UI_IN_MAX

(* How far from a widget's edge a part of it is drawn. *)
stadef UI_STEP_MAX = 12 * PX_MAX
typedef UiStep = [v:int | ~UI_STEP_MAX <= v; v <= UI_STEP_MAX] int(v)

(* The free pixels a widget keeps between its edge and its text. *)
typedef UiPad = natLte(40)

(* The icons; UI_ICON_NONE draws nothing. *)
datatype UiIcon =
    | UI_ICON_NONE
    | UI_ICON_RIGHT_ARROW
    | UI_ICON_DOWN_ARROW
    | UI_ICON_LEFT_ARROW
    | UI_ICON_CHECK
    | UI_ICON_CLOSE
    | UI_ICON_FOLDER
    | UI_ICON_SEARCH
    | UI_ICON_SETTINGS
    | UI_ICON_SIDEBAR
    | UI_ICON_EDIT
    | UI_ICON_EYE
    | UI_ICON_BOOK
    | UI_ICON_PENCIL
    | UI_ICON_CHEVRON_RIGHT
    | UI_ICON_NEW_FOLDER
    | UI_ICON_SORT
    | UI_ICON_TICK
    | UI_ICON_MORE
    | UI_ICON_MENU
    | UI_ICON_PLUS
    | UI_ICON_CUT
    | UI_ICON_COPY
    | UI_ICON_PASTE
    | UI_ICON_TEXT
    | UI_ICON_LINK
    | UI_ICON_SAVE
    | UI_ICON_PULSE
    | UI_ICON_KEYS
    | UI_ICON_CODE

(* Two-state visual flags and orientation (Toggle lives in flag.sats). *)
datatype Axis =
      Horizontal
    | Vertical

fun is_vertical(a: Axis):<> bool

(* How a widget looks by its state: the pressed or active one wins over a hovered one. *)
datatype WidgetLook =
      LookActive
    | LookHover
    | LookIdle

fun widget_look(active: Toggle, hover: Toggle):<1> WidgetLook
fun look_color(look: WidgetLook, active: uint, hover: uint, idle: uint):<> uint

(* The right side is drawn at x + w - th and the bottom one at y + h - th: the caller's box ends
   where a rectangle can start (DrawPlace, RectTop). *)
fun ui_draw_border
    {x,w,y,h:int |
        ~UI_IN_MAX <= x;
        x <= UI_IN_MAX;
        ~UI_PX_MAX <= w;
        w <= UI_PX_MAX;
        x + w <= DRAW_PLACE_MAX;
        ~UI_IN_MAX <= y;
        y <= UI_IN_MAX;
        ~WINDOW_Y_MAX <= h;
        h <= WINDOW_Y_MAX;
        y + h <= WINDOW_Y_MAX + WINDOW_Y_MAX
    }
(
    r: !Rend,
    x: int(x),
    y: int(y),
    w: int(w),
    h: int(h),
    th: [t:pos | t <= 2] int(t),
    col: uint
):<1> void
(* The box may be as tall as a view (a name tip of many lines), so its height is a window distance. *)
fun ui_draw_shadow(r: !Rend, x: UiIn, y: UiIn, w: UiLen, h: WindowY, rad: UiPad):<1> void
fun ui_draw_icon(f: !Font, r: !Rend, icon: UiIcon, x: UiIn, y: UiIn, sz: PxNat, col: uint):<1> void

fun ui_divider(r: !Rend, x: UiIn, y: UiIn, len: UiLen, is_vert: Axis):<1> void
fun ui_badge(f: !Font, r: !Rend, x: UiX, y: UiY, s: string, bg_col: uint, text_col: uint):<1> void
fun ui_button(
    f: !Font,
    r: !Rend,
    x: UiX,
    y: UiY,
    w: UiLen,
    h: UiLen,
    text: string,
    is_hover: Toggle,
    is_active: Toggle
):<1> void
fun ui_hover_label(
    f: !Font,
    r: !Rend,
    x: Px,
    y: Px,
    w: PxNat,
    h: PxNat,
    text: string,
    is_hover: Toggle
):<1> void
fun ui_expander(
    f: !Font,
    r: !Rend,
    x: UiIn,
    y: UiIn,
    is_expanded: Toggle,
    is_hover: Toggle
):<1> void

(* ---- Scroll bars ---- A track of track pixels stands for total (pixels or rows), of which vis
   show. The thumb is as long as its share of the track, SCROLLBAR_MIN_THUMB at least, and its
   start goes from 0 (scroll 0) to the track's end (the last page): it is never past the track. *)
typedef ThumbOff(h:int) = [o:nat | o == 0 || o <= h] int(o)

(* A thumb is longer than its track only at the minimum; one with nothing to scroll is its track. *)
typedef ThumbLen(h:int) = [l:int | ~UI_PX_MAX <= l; l == 18 || l <= h] int(l)

typedef ScrollThumb(h:int) = @{
    off = ThumbOff(h),
    len = ThumbLen(h)
}

stadef SCROLL_SHOWS(t:int,v:int) =
    0 < v && v < t && v <= SCALE_PART_MAX && t <= DOC_PX_MAX + DOC_PX_MAX

(* The thumb with the content at scroll; one above the top or past the end is at that end. *)
fun scroll_thumb{h:int | ~2147483647 <= h; h <= 2147483647}{t,v:int | SCROLL_SHOWS(t,v)}(
    track: int(h),
    total: llint(t),
    vis: llint(v),
    scroll: DocYD
):<> ScrollThumb(h)
(* The scroll that puts the thumb's start at pixels down the track (kept on the track). *)
fun scroll_at_thumb{h:int | ~2147483647 <= h; h <= 2147483647}{t,v:int | SCROLL_SHOWS(t,v)}(
    track: int(h),
    total: llint(t),
    vis: llint(v),
    at: DocYD
):<> [s:nat | s <= t] llint(s)
fun ui_scroll_bar(
    r: !Rend,
    x: UiX,
    y: UiY,
    w: UiLen,
    h: UiLen,
    is_vert: Axis,
    total_len: DocYD,
    visible_len: UiLen,
    scroll_pos: DocYD,
    is_hover: Toggle,
    is_dragging: Toggle
):<1> void
fun ui_line_edit_draw(
    f: !Font,
    r: !Rend,
    x: UiX,
    y: UiY,
    w: UiLen,
    h: UiLen,
    b: !Buf,
    cursor: Sz,
    mark: Sz,
    is_focused: Toggle,
    placeholder: string
):<1> void
fun ui_pane_begin(r: !Rend, x: UiIn, y: UiIn, w: UiLen, h: UiLen, bg_col: uint):<1> void
fun ui_pane_draw_header(
    f: !Font,
    r: !Rend,
    x: Px,
    y: Px,
    w: PxNat,
    title: string,
    has_close: Toggle
):<1> void

fun ui_menu_bar_button(
    f: !Font,
    r: !Rend,
    x: Px,
    y: Px,
    w: PxNat,
    h: PxNat,
    text: string,
    is_active: Toggle,
    is_hover: Toggle
):<1> void
fun ui_icon_button(
    f: !Font,
    r: !Rend,
    icon: UiIcon,
    text: string,
    x: Px,
    y: Px,
    w: PxNat,
    h: PxNat,
    is_active: Toggle,
    is_hover: Toggle
):<1> void
fun ui_icon_only_button(
    f: !Font,
    r: !Rend,
    icon: UiIcon,
    x: UiX,
    y: UiY,
    sz: PxNat,
    is_active: Toggle,
    is_hover: Toggle
):<1> void

(* The half under the pointer: 0 the left one, 1 the right one, ~1 none. *)
typedef SegmentHover = [i:int | ~1 <= i; i <= 1] int(i)

fun ui_segmented_pair(
    f: !Font,
    r: !Rend,
    x: UiX,
    y: WindowY,
    w: UiLen,
    h: UiLen,
    left_lbl: string,
    right_lbl: string,
    right_active: Toggle,
    hover_idx: SegmentHover
):<1> void
(* The search box without its text: the frame, and the magnifier centered in the top icon_h
   pixels (the first row of a box of several). *)
fun ui_search_input_frame(
    f: !Font,
    r: !Rend,
    x: UiX,
    y: UiY,
    w: UiLen,
    h: UiLen,
    icon_h: UiLen,
    is_focused: Toggle
):<1> void
(* The width a ui_cell without an icon gives its label: w and depth as for ui_cell, value_w
   the width of its value text (0 without one). A wider label is cut. *)
fun ui_cell_label_room(w: UiLen, depth: TreeDepth, value_w: PxNat):<> UiLenNat
fun ui_cell(
    f: !Font,
    r: !Rend,
    x: UiX,
    y: UiY,
    w: UiLen,
    h: UiLen,
    depth: TreeDepth,
    is_expandable: Toggle,
    is_expanded: Toggle,
    icon: UiIcon,
    label: string,
    value_text: string,
    is_selected: Toggle,
    is_hover: Toggle
):<1> void
fun ui_loading_overlay(
    f: !Font,
    r: !Rend,
    w: PxPos,
    h: PxPos,
    progress_pct: natLte(100),
    title: string,
    status_msg: string
):<1> void
fun ui_error_label(f: !Font, r: !Rend, x: Px, y: Px, text: string):<1> void
fun ui_help_label(f: !Font, r: !Rend, x: Px, y: Px, text: string):<1> void
(* The count of leading bytes of p[0, n) that fit max_w pixels; without bytes or width it is 0. *)
fun ui_fit_str_bytes{n:int}(
    f: !Font,
    r: !Rend,
    p: ptr,
    n: int(n),
    max_w: UiLen
):<1> [k:nat | k == 0 || k <= n] int(k)

dataprop SPAN_FITS(bw:int,off:int,cw:int) =
    | {bw,off,cw:nat | off + cw <= bw} SpanFits(bw, off, cw) of ()

fun ui_inner_span{bw,pl,pr:nat}(
    bw: int(bw),
    pl: int(pl),
    pr: int(pr)
):<> [off,cw:nat | off + cw <= bw] (SPAN_FITS(bw, off, cw) | int(off), int(cw))

(* The offset of a tw wide text in a cw wide span: its middle when centered, else the start. *)
fun ui_align_in_span_of{cw,tw:nat | tw <= cw}(
    cw: int(cw),
    tw: int(tw),
    centered: Toggle
):<> [dx:nat | dx + tw <= cw] int(dx)

fun ui_draw_fitted_text{x,w:int | UI_BOX(x,w)}(
    f: !Font,
    r: !Rend,
    bx: int(x),
    by: UiY,
    bw: int(w),
    bh: UiLen,
    pad_l: UiPad,
    pad_r: UiPad,
    centered: Toggle,
    text: string,
    col: uint
):<1> void

fun ui_draw_fitted_buf{x,w:int | UI_BOX(x,w)}(
    f: !Font,
    r: !Rend,
    bx: int(x),
    by: UiY,
    bw: int(w),
    bh: UiLen,
    pad_l: UiPad,
    pad_r: UiPad,
    centered: Toggle,
    b: !Buf,
    col: uint
):<1> void
