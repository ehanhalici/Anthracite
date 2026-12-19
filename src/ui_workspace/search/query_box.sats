staload "flag.sats"
staload "foundation/pixel.sats"
staload "mem.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "core_render/render.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/commands/ui_menu.sats"
staload "ui_workspace/search/ui_search.sats"
staload "ui_workspace/visual/visual_navigation.sats"

(* The search query in its box: one line of text wrapped by the note's rules (the same break
   points, row plans, caret places and right-to-left rows), on the rows search_geometry_ex gives
   the box. *)

(* The query's rows in a panel of this width; the caller disposes them. An empty query has none. *)
fun query_rows(f: !Font, query: !Buf, panel_w: PxPos):<1> VisualRows

(* How many rows the query wraps to (0 for an empty one). *)
fun query_row_count(rows: !VisualRows):<> RowCount

(* The colors of the box's text, selection, caret and placeholder. *)
typedef QueryInk = @{
    text = uint,
    selection = uint,
    caret = uint,
    placeholder = uint
}

(* The text in the box of the geometry, with its selection and caret. A query of more rows than the
   box shows is drawn so that the caret's row is seen; without the focus its first rows are. A
   panel too short to reach the box shows nothing. *)
fun query_box_draw(
    f: !Font,
    r: !Rend,
    rows: !VisualRows,
    sel: LineSelection,
    g: SearchGeometry,
    ink: QueryInk,
    panel_w: PxPos,
    panel_h: PxPos,
    is_focused: Toggle,
    placeholder: string,
    scratch: &Buf >> _
):<1> void

(* The caret one row up or down at the same x, as in the note; in the first (last) row it stays. *)
fun query_vertical(
    f: !Font,
    query: !Buf,
    sel: &LineSelection >> _,
    panel_w: PxPos,
    edit: VerticalEdit,
    scratch: &Buf >> _
):<1> void
