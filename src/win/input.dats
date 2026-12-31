#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "win/input.sats"

fn kind_code(k: EvKind):<> natLte(12) =
    case+ k of
    | KindNone() => 0
    | KindClose() => 1
    | KindResize() => 2
    | KindExpose() => 3
    | KindKey() => 4
    | KindDown() => 5
    | KindUp() => 6
    | KindMotion() => 7
    | KindWheel() => 8
    | KindSelReq() => 9
    | KindSelNotify() => 10
    | KindSelClear() => 11
    | KindSystem() => 12

implement is_kind_ev(a, b) = kind_code(a) = kind_code(b)

implement key_press_free(k) = let
    val+ ~KeyPressOf(_, ch, _) = k
in
    case+ ch of
    | ~Some_vt(_) => ()
    | ~None_vt() => ()
end

implement key_press_key(k) = let
    val+ @KeyPressOf(key, _, _) = k
    val r = key
    prval () = fold@(k)
in
    r
end

implement key_press_mods(k) = let
    val+ @KeyPressOf(_, _, mods) = k
    val r = mods
    prval () = fold@(k)
in
    r
end

implement key_press_ctrl(k) = let
    val m = key_press_mods(k)
in
    m.ctrl
end

implement key_press_shift(k) = let
    val m = key_press_mods(k)
in
    m.shift
end

implement key_press_char(k) = let
    val+ @KeyPressOf(_, ch, _) = k
    val c = (
        case+ ch of
        | Some_vt(c) => c
        | None_vt() => 0
    ): [r:nat | r <= 122] int(r)
    prval () = fold@(k)
in
    c
end

implement key_code(k) =
    case+ k of
    | KeyLeft() => 257
    | KeyRight() => 258
    | KeyUp() => 259
    | KeyDown() => 260
    | KeyBackspace() => 261
    | KeyDelete() => 262
    | KeyHome() => 263
    | KeyEnd() => 264
    | KeyReturn() => 265
    | KeyTab() => 266
    | KeyEscape() => 267
    | KeyPageUp() => 268
    | KeyPageDown() => 269

implement key_press_is(k, key) = key_press_key(k) = key_code(key)

(* The X11 number of a button. *)
fn btn_code(b: Btn):<> [n:int | 1 <= n; n <= 5] int(n) =
    case+ b of
    | BtnLeft() => 1
    | BtnMiddle() => 2
    | BtnRight() => 3
    | BtnWheelUp() => 4
    | BtnWheelDown() => 5

implement is_btn(a, b) = btn_code(a) = btn_code(b)
