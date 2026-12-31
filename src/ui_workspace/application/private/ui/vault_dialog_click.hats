(* Kasa penceresi tıklama işleme; geometri vault_dialog.hats içindedir. *)

(* Row n - left and the rows after it (the measure left), y the top of that row: the row under
   py, or ~1 when none is. *)
fun vault_row_at_loop
    {left,n:nat | left <= n; n <= 8}
    {t:int | ~VAULT_PX_MAX <= t; t <= VAULT_PX_MAX + VAULT_ROWS_Y_MAX + (n - left) * VAULT_ROW_MAX}
    .<left>.
(
    left: int(left),
    n: int(n),
    f: !Font,
    r: !Rend,
    s: &App_record,
    g: VaultGeo,
    y: int(t),
    py: Px
): [k:int | ~1 <= k; k < n] int(k) =
    if left = 0 then
        ~1
    else let
        val vi = arith_sub(n, left)
        val hgt = vault_row_height(g.lh, vault_row_lines(f, r, s, g.list_w, vi))
    in
        if py >= y andalso py < arith_add(y, hgt) then
            vi
        else
            vault_row_at_loop(
                arith_sub(left, 1),
                n,
                f,
                r,
                s,
                g,
                arith_add(arith_add(y, hgt), VAULT_DIALOG_ROW_GAP),
                py
            )
    end

fun vault_row_at(f: !Font, r: !Rend, s: &App_record, g: VaultGeo, x: Px, y: Px): TabIx =
    if x >= vault_row_x(g) andalso x < arith_add(vault_row_x(g), vault_row_w(g)) then let
        val k = g.rows
    in
        vault_row_at_loop(k, k, f, r, s, g, arith_add(g.my, g.rows_y), y)
    end else
        ~1

fun vault_close_dialog(s: &App_record >> _): void =
    if buf_len(s.vault) > 0 then
        s.vault_select := Off
    else
        ()

(* The folder the system gives this program alone is the vault from now on. *)
fun vault_open_own(pf: !Ingress | s: &App_record >> _): void =
    case+ ingress_own_notes(pf | ) of
    | ~Some_vt(folder) => switch_to_vault(pf | s, folder)
    | ~None_vt() => ()

(* A press on the button of a path's field: that of the folder of the program where the system has a window for the
   others. *)
fun vault_click_open(pf: !Ingress | s: &App_record >> _): void =
    if ingress_has_folder_dialog() then
        vault_open_own(pf | s)
    else if buf_len(s.promptb) > 0 then
        vault_open_from_prompt(pf | s)
    else
        ()

fun vault_click_buttons(pf: !Ingress | s: &App_record >> _, g: VaultGeo, x: Px, y: Px): void = let
    val cs = VAULT_DIALOG_CLOSE_SIZE
    val on_open =
        in_rect(x, y, vault_button_x(g), arith_add(g.my, g.input_y), g.button_w, vault_input_h(g))
    val on_choose =
        ingress_has_folder_dialog()
            andalso in_rect(
                x,
                y,
                arith_add(g.mx, g.list_x),
                arith_add(g.my, g.input_y),
                g.input_w,
                vault_input_h(g)
            )
    val on_close = in_rect(x, y, vault_close_x(g), vault_close_y(g), cs, cs)
    val outside = not(in_rect(x, y, g.mx, g.my, g.dw, g.dh))
in
    if on_open then
        vault_click_open(pf | s)
    else if on_choose then
        ingress_folder_ask(pf | "")
    else if on_close orelse outside then
        vault_close_dialog(s)
    else
        ()
end

fun handle_vault_select_click(
    pf: !Ingress | s: &App_record >> _,
    f: !Font,
    r: !Rend,
    x: Px,
    y: Px,
    w: PxPos,
    h: PxPos
): void = let
    val () = font_set_px(f, s.fontpx)
    val g = vault_geo(f, r, s, w, h)
    val row = vault_row_at(f, r, s, g, x, y)
in
    if row >= 0 then
        select_vault_row(pf | s, row)
    else
        vault_click_buttons(pf | s, g, x, y)
end
