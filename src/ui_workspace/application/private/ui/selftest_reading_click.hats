(* A click on a link in reading mode opens its note the way a click in edit mode does: a
   markdown link whose target is a path of the vault (no extension, non-ASCII letters, a
   .md suffix, %20 for a space) and a wiki link. The link is found where it is drawn (the
   hit test of the link box, link_peek_find), pressed and released at that point, and the
   tab in place must then hold the note the link names. *)
macdef CLICK_TEST_W = 1000
macdef CLICK_TEST_H = 700

fun selftest_click_vault(pf: !Ingress | root: string): void = let
    val () = selftest_scroll_dir(pf | root, "click-vault")
    val () = selftest_scroll_dir(pf | root, "click-vault/din")
    val () = selftest_scroll_dir(pf | root, "click-vault/din/okunuş")
    val () = selftest_peek_text(pf | root, "click-vault/din/okunuş/dad.md", "# Dad\nhedef\n")
in
    selftest_peek_text(pf | root, "click-vault/din/a b.md", "# Boşluk\nhedef\n")
end

fun selftest_click_state(pf: !Ingress | root: string, name: string, text: string): App_record = let
    val () = selftest_peek_text(pf | root, name, text)
    val vault = selftest_fixture_path(root, "click-vault")
    val source = selftest_fixture_path(root, name)
    val tabs = app_tabs_open(pf | TNil(), source)
    var km = keymap_empty()
    val () = config_load_keybindings(pf | km)
in
    app_record_make(
        vault,
        tabs,
        buf_make(0),
        buf_make(0),
        buf_make(0),
        0,
        buf_make(0),
        buf_make(0),
        buf_make(0),
        0,
        buf_make(0),
        buf_make(0),
        buf_make(0),
        18,
        18,
        ViewRead(),
        false,
        0,
        0,
        true,
        280,
        0,
        km,
        ClosedNone(),
        ingress_now(pf | )
    )
end

(* Where the link to rel is drawn on the first row of the note. *)
fun selftest_click_point(a: !App, f: !Font, r: !Rend, rel: string): Option_vt(@(Px, Px)) =
    case+ a of
    | @APP(s) => let
            val y = selftest_peek_row(s, 0)
            val found = selftest_peek_find(f, r, s, y, rel)
            prval () = fold@(a)
        in
            case+ found of
            | ~Some_vt(x) => Some_vt(@(x, y))
            | ~None_vt() => None_vt()
        end

fun selftest_click_pointer(x: Px, y: Px): Pointer =
    @{btn = BtnLeft(), x = x, y = y, mods = @{ctrl = false, shift = false, alt = false}}

fun selftest_click_press(pf: !Ingress | a: !App, f: !Font, r: !Rend, x: Px, y: Px): void = let
    val b = selftest_click_pointer(x, y)
    val rest = app_press(pf | a, f, b, CLICK_TEST_W, CLICK_TEST_H)
    val fx = app_press_rest(pf | a, f, r, b, CLICK_TEST_W, CLICK_TEST_H, rest)
in
    app_release(pf | a, b, CLICK_TEST_W)
end

(* The tab in place now holds the file at path. *)
fun selftest_click_opened(a: !App, path: !Buf): bool =
    case+ a of
    | @APP(s) => let
            val same = tabs_idx_path_eq(s.tabs, s.active, path)
            prval () = fold@(a)
        in
            same
        end

(* Two frames lay the note out; the link is pressed where it is drawn. *)
fun selftest_click_run(
    pf: !Ingress | a: !App,
    f: !Font,
    r: !Rend,
    rel: string,
    want: !Buf
): bool = let
    val () = selftest_peek_frame(pf | a, f, r)
    val () = selftest_peek_frame(pf | a, f, r)
in
    case+ selftest_click_point(a, f, r, rel) of
    | ~Some_vt(@(x, y)) => let
            val () = selftest_click_press(pf | a, f, r, x, y)
        in
            selftest_click_opened(a, want)
        end
    | ~None_vt() => false
end

fun selftest_click_case(
    pf: !Ingress | r: !Rend,
    root: string,
    label: string,
    name: string,
    text: string,
    rel: string,
    target: string
): bool = let
    val state = selftest_click_state(pf | root, name, text)
    val f = font_open()
    val native = workspace_font_start(pf | f)
    var app = APP(state)
    val want = selftest_fixture_path(root, target)
    val ok = selftest_click_run(pf | app, f, r, rel, want)
    val () = println!("event=reading_click case=", label, " opened=", ok)
    val () = buf_free(want)
    val () = font_free(f)
    val+ ~APP(s) = app
    val () = selftest_search_release(s)
in
    native andalso ok
end

fun selftest_reading_click(pf: !Ingress | r: !Rend, root: string): int = let
    val () = selftest_click_vault(pf | root)
    val plain = selftest_click_case(
        pf | r,
        root,
        "relative_path",
        "click-vault/p1.md",
        "[d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val suffixed = selftest_click_case(
        pf | r,
        root,
        "md_suffix",
        "click-vault/p2.md",
        "[d](din/okunuş/dad.md)\n",
        "din/okunuş/dad.md",
        "click-vault/din/okunuş/dad.md"
    )
    val wiki = selftest_click_case(
        pf | r,
        root,
        "wiki_path",
        "click-vault/p4.md",
        "[[din/okunuş/dad]]\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x0 = selftest_click_case(
        pf | r,
        root,
        "prefix_text",
        "click-vault/q0.md",
        "Bkz. [d](din/okunuş/dad) son\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x1 = selftest_click_case(
        pf | r,
        root,
        "list",
        "click-vault/q1.md",
        "- [d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x2 = selftest_click_case(
        pf | r,
        root,
        "quote",
        "click-vault/q2.md",
        "> [d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x3 = selftest_click_case(
        pf | r,
        root,
        "heading",
        "click-vault/q3.md",
        "# [d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x4 = selftest_click_case(
        pf | r,
        root,
        "bold_before",
        "click-vault/q4.md",
        "**kalın** [d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x5 = selftest_click_case(
        pf | r,
        root,
        "code_before",
        "click-vault/q5.md",
        "`kod` [d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x6 = selftest_click_case(
        pf | r,
        root,
        "long_text",
        "click-vault/q6.md",
        "[din okunuş dad](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val x7 = selftest_click_case(
        pf | r,
        root,
        "ordered",
        "click-vault/q7.md",
        "1. [d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val y1 = selftest_click_case(
        pf | r,
        root,
        "after_link",
        "click-vault/r1.md",
        "[a](https://example.com) ve [b](din/okunuş/dad) bitti\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val y2 = selftest_click_case(
        pf | r,
        root,
        "after_bold_wrapped",
        "click-vault/r2.md",
        "**bir** *iki* `üç` ~~dört~~ [x](https://example.com) [d](din/okunuş/dad)\n",
        "din/okunuş/dad",
        "click-vault/din/okunuş/dad.md"
    )
    val missing = selftest_click_case(
        pf | r,
        root,
        "missing_target",
        "click-vault/m0.md",
        "[d](din/okunuş/yok)\n",
        "din/okunuş/yok",
        "click-vault/din/okunuş/yok.md"
    )
in
    if plain
        andalso missing
        andalso suffixed
        andalso wiki
        andalso x0
        andalso x1
        andalso x2
        andalso x3
        andalso x4
        andalso x5
        andalso x6
        andalso x7
        andalso y1
        andalso y2
    then
        1
    else
        0
end
