(* The file explorer's header: its title, then new note, new folder and sort buttons at the
   right edge. A new note or folder goes where the user last clicked in the tree
   (prompt_fill_paths): into the selected folder, beside the selected file, or into the
   vault root when nothing is selected (a click below the last row). *)
datatype ExplorerButton =
      ExplorerNone
    | ExplorerNewNote
    | ExplorerNewDir
    | ExplorerSort

macdef EXPLORER_BTN_SIZE = 28
macdef EXPLORER_BTN_GAP = 4
macdef EXPLORER_BTN_PAD_R = 8

(* The left edge of button i (0 new note, 1 new folder, 2 sort): the sidebar's width less the right
   pad, the button and the (2 - i) buttons and gaps after it. *)
fun explorer_button_x{i:nat | i <= 2}(s: &App_record, i: int(i)): Px = let
    val right = arith_sub(s.sidew, arith_add(EXPLORER_BTN_PAD_R, EXPLORER_BTN_SIZE))
in
    arith_sub(right, arith_mul(arith_sub(2, i), arith_add(EXPLORER_BTN_SIZE, EXPLORER_BTN_GAP)))
end

(* The buttons are centred in the pane header, below the top bar (hdr_h >= 32 > the button). *)
fun explorer_button_y(s: &App_record): PxSum =
    arith_add(s.tb_h, arith_ndiv(arith_sub(s.hdr_h, EXPLORER_BTN_SIZE), 2))

fun explorer_button_has{i:nat | i <= 2}(s: &App_record, i: int(i), x: Px, y: PxSum): bool = let
    val bx = explorer_button_x(s, i)
    val by = explorer_button_y(s)
in
    ige(x, bx)
        andalso ilt(x, arith_add(bx, EXPLORER_BTN_SIZE))
        andalso ige(y, by)
        andalso ilt(y, arith_add(by, EXPLORER_BTN_SIZE))
end

fun explorer_button_at(s: &App_record, x: Px, y: PxSum): ExplorerButton =
    if not(is_side_files(s.side)) then
        ExplorerNone
    else if explorer_button_has(s, 0, x, y) then
        ExplorerNewNote
    else if explorer_button_has(s, 1, x, y) then
        ExplorerNewDir
    else if explorer_button_has(s, 2, x, y) then
        ExplorerSort
    else
        ExplorerNone

fun sort_menu_open(s: &App_record): bool =
    not(is_menu_none(s.menu))
        andalso (
            case+ s.menu_var of
            | MenuVarSort() => true
            | MenuVarEditText() => false
            | MenuVarImage() => false
            | MenuVarReadText() => false
            | MenuVarTreeItem() => false
            | MenuVarTreeEmpty() => false
        )

fun draw_explorer_button(
    f: !Font,
    r: !Rend,
    s: &App_record,
    i: natLte(2),
    icon: UiIcon,
    active: bool
): void =
    ui_icon_only_button(
        f,
        r,
        icon,
        explorer_button_x(s, i),
        explorer_button_y(s),
        EXPLORER_BTN_SIZE,
        toggle_of(active),
        toggle_of(explorer_button_has(s, i, s.hoverx, s.hovery))
    )

fun draw_explorer_header(f: !Font, r: !Rend, s: &App_record): void = let
    (* clamp: a sidebar narrower than the three buttons leaves the title no width *)
    val title_w = max(0, explorer_button_x(s, 0))
    val () =
        ui_draw_fitted_text(f, r, 0, s.tb_h, title_w, s.hdr_h, 12, 4, Off, "Gezgin", col_heading())
    val note_on = is_prompt_newfile(s.prompt)
    val dir_on = is_prompt_newfolder(s.prompt)
    val sort_on = sort_menu_open(s)
    val () = draw_explorer_button(f, r, s, 0, UI_ICON_EDIT, note_on)
    val () = draw_explorer_button(f, r, s, 1, UI_ICON_NEW_FOLDER, dir_on)
in
    draw_explorer_button(f, r, s, 2, UI_ICON_SORT, sort_on)
end
