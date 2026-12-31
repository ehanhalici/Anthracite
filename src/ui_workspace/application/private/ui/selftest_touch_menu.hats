(* A row with a submenu under a pointer that rests: the mouse opens the submenu, a finger does not. The submenu would else
   lie under the finger before its press, and one tap would choose from it. *)
macdef TOUCH_MENU_W = 360
macdef TOUCH_MENU_H = 600

(* The pointer goes down the menu, 8 pixels a step; true when a submenu came up. *)
fun selftest_menu_rested{k:nat | k <= 75} .<k>. (
    left: int(k),
    s: &App_record >> _,
    f: !Font,
    r: !Rend
): bool =
    if left = 0 then
        false
    else let
        val x = px_near(arith_add(s.menux, 20))
        val () = menu_hover_update(s, f, r, x, arith_mul(left, 8), TOUCH_MENU_W, TOUCH_MENU_H)
    in
        if not(is_sub_none(s.menu_sub)) then
            true
        else
            selftest_menu_rested(left - 1, s, f, r)
    end

fun selftest_menu_opened(s: &App_record >> _, f: !Font, r: !Rend, finger: Toggle): bool = let
    val () = s.touch.seen := finger
    val () = s.menu := MenuText
    val () = s.menu_var := MenuVarEditText
    val () = s.menu_sub := SubNone
    val () = s.menux := 100
    val () = s.menuy := 60
    val () = s.menuw := 240
in
    selftest_menu_rested(75, s, f, r)
end

fun selftest_touch_menu_state(pf: !Ingress | root: string): App_record = let
    val () = selftest_scroll_dir(pf | root, "touch-vault")
    val () = selftest_scroll_note(pf | root, "touch-vault/not.md")
    val vault = need_path_in(root, "touch-vault")
in
    selftest_app_make(pf | vault, TNil(), ViewEdit())
end

fun selftest_touch_menu(pf: !Ingress | r: !Rend, root: string): natLte(1) = let
    var s: App_record = selftest_touch_menu_state(pf | root)
    val f = font_open()
    val native = engine_ready(workspace_font_start(pf | f))
    val () = font_set_px(f, 18)
    val () = s.last_w := TOUCH_MENU_W
    val () = s.last_h := TOUCH_MENU_H
    val mouse = selftest_menu_opened(s, f, r, Off)
    val finger = selftest_menu_opened(s, f, r, On)
    val () = font_close(f, r)
    val () = selftest_search_release(s)
    val () = println!("event=touch_menu mouse_opens=", mouse, " finger_opens=", finger)
in
    if native andalso mouse andalso not(finger) then
        1
    else
        0
end
