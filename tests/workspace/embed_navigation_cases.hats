(* The text of the embed nested in the first tab's embed: it stands alone in its file, so its
   box starts at the column of the outer text. *)
#include "./../support/test_compare.hats"

fun nested_link_x(f: !Font, r: !Rend, tabs: !Tabs): [x:nat | x <= TEXT_X_MAX(1) + PX_MAX] int(x) =
    embed_text_x(f, selection_x(f, r, tabs))

fun navigation_kind_matches(kind: EmbedNavigationKind, external: bool): bool =
    case+ kind of
    | EmbedNavigationNone() => false
    | EmbedNavigationFile() => not(external)
    | EmbedNavigationExternal() => external
    | EmbedNavigationUntold() => false

fun navigation_kind_code(kind: EmbedNavigationKind): int =
    case+ kind of
    | EmbedNavigationNone() => 0
    | EmbedNavigationFile() => 1
    | EmbedNavigationExternal() => 2
    | EmbedNavigationUntold() => 3

fun nested_link_check(
    f: !Font,
    r: !Rend,
    tabs: !Tabs,
    root: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    expected: !Buf,
    anchor_text: string,
    external: bool
): bool = let
    val () = selection_parent_draw(f, r, tabs, root, cache, scratch)
    val x = nested_link_x(f, r, tabs) + 1
    val y = selection_top(tabs, 0) + 1
    val selected =
        tabs_embed_select(f, r, tabs, 0, x, y, 0, 640, font_line_h(f), root, cache, scratch, Off)
    var path: Buf = buf_make(0)
    var anchor: Buf = buf_make(0)
    val kind = test_embed_navigation(cache, root, path, anchor)
    val matched =
        buffer_equal_from(path, expected, 0)
            andalso (
                case+ strlen_of(anchor_text) of
                | ~StrlenFits(length) =>
                    ieq(buf_len(anchor), length)
                        andalso test_text_token_is(anchor, 0, length, anchor_text)
                | ~StrlenTooLong() => false
            )
    val extended = tabs_embed_select(
        f,
        r,
        tabs,
        0,
        x + 12,
        y,
        0,
        640,
        font_line_h(f),
        root,
        cache,
        scratch,
        On
    )
    val dragged =
        case+ test_embed_navigation(cache, root, path, anchor) of
        | EmbedNavigationNone() => true
        | EmbedNavigationFile() => false
        | EmbedNavigationExternal() => false
        | EmbedNavigationUntold() => false
    val () = buf_free(path)
    val () = buf_free(anchor)
    val () = cache_clear_embed_selection(cache)
in
    selected
        andalso navigation_kind_matches(kind, external)
        andalso matched
        andalso extended
        andalso dragged
end

fun nested_link_fixture(f: !Font, r: !Rend, root: !Buf): Nat = let
    val outer = write_note(root, "nav-outer.md", "![[nav-inner]]\n")
    val inner = write_note(root, "nav-inner.md", "[[nav-destination#^target|deep]]\n")
    val destination = write_note(root, "nav-destination.md", "destination ^target\n")
    val source = bytes("![[nav-outer]]\n")
    var d: Doc = doc_open()
    val length = buf_len(source)
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    val tabs = TCons(d, buf_make(0), buf_make(0), 0LL, TNil())
    var cache: Cache = cache_empty()
    var scratch: Buf = buf_make(256)
    val deepest = nested_link_check(f, r, tabs, root, cache, scratch, destination, "^target", false)
    val replaced = write_note(root, "nav-inner.md", "plain\n")
    val () = buf_free(replaced)
    val nested_box = nested_link_check(f, r, tabs, root, cache, scratch, inner, "", false)
    val replaced = write_note(root, "nav-inner.md", "[[#^target|deep]]\n\nvalue ^target\n")
    val () = buf_free(replaced)
    val same_file = nested_link_check(f, r, tabs, root, cache, scratch, inner, "^target", false)
    val replaced = write_note(root, "nav-inner.md", "[deep](https://example.org)\n")
    val () = buf_free(replaced)
    val url = bytes("https://example.org")
    val external = nested_link_check(f, r, tabs, root, cache, scratch, url, "", true)
    val () = buf_free(url)
    val () = pending_work_publish(tabs_free(tabs))
    val () = pending_work_publish(cache_free(cache))
    val () = buf_free(scratch)
    val a = fs_unlink(buf_cstr(outer))
    val b = fs_unlink(buf_cstr(inner))
    val c = fs_unlink(buf_cstr(destination))
    val () = buf_free(outer)
    val () = buf_free(inner)
    val () = buf_free(destination)
    val () = println!(
        "event=embed_navigation deepest=",
        deepest,
        " nested_box=",
        nested_box,
        " same_file=",
        same_file,
        " external=",
        external
    )
in
    test_miss(deepest
        andalso nested_box
        andalso same_file
        andalso external
        andalso ieq(a, 0)
        andalso ieq(b, 0)
        andalso ieq(c, 0))
end

(* Without shaped text an embed's text is laid out at the width it is drawn at: the pane's column
   less the gutter, whatever the width of the document the embed is in (a fresh document has
   none yet). *)
fun unshaped_width_of(f: !Font, r: !Rend, tabs: !Tabs): int =
    case+ tabs of
    | TNil() => 0
    | TCons(d, p, t, sc, rest) => let
            val node = first_embed(d, doc_node_count(d), 0)
        in
            if node < 0 then
                0
            else
                embed_box_text_width(f, r, d, node, 0, 640, 100)
        end

fun unshaped_width_check(f: !Font, r: !Rend): Nat = let
    val source = bytes("![[nav-plain-outer]]\n")
    var d: Doc = doc_open()
    val length = buf_len(source)
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    val tabs = TCons(d, buf_make(0), buf_make(0), 0LL, TNil())
    val width = unshaped_width_of(f, r, tabs)
    val expected = column_w(640) - 44
    val () = println!("event=embed_unshaped_width width=", width, " expected=", expected)
    val () = pending_work_publish(tabs_free(tabs))
in
    test_miss(ieq(width, expected))
end

fun unshaped_width_fixture(r: !Rend): Nat = let
    val f = font_open()
    val primary = font_use_file(f, argument_at(3))
    and fallback = font_use_fallback_file(f, argument_at(4))
    val () = font_set_px(f, 16)
    val errors =
        if primary andalso fallback andalso not(font_text_active(f)) then
            unshaped_width_check(f, r)
        else
            1
    val () = font_close(f, r)
in
    errors
end

(* The widest embed_box_indent of the nodes of d from i on. *)
fun widest_indent{n,t:nat}{i:nat | i <= n} .<n-i>. (
    f: !Font,
    r: !Rend,
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    widest: int
): int =
    if i >= n then
        widest
    else
        widest_indent(f, r, d, n, i + 1, max(widest, embed_box_indent(f, r, d, i)))

fun doc_widest_indent{n,t:nat}(f: !Font, r: !Rend, d: !DocOf(n, t)): int =
    widest_indent(f, r, d, doc_node_count(d), 0, 0)

fun push_tabs{k:nat} .<k>. (left: int(k), text: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = buf_push(text, CHAR_TAB)
    in
        push_tabs(left - 1, text)
    end

(* The indent of an embed behind that many tabs. *)
fun tabbed_indent(f: !Font, r: !Rend, tabs: Nat): int = let
    var source: Buf = buf_make(64)
    val () = push_tabs(tabs, source)
    val () = buffer_append_string(source, "![[nav-indent]]\n")
    val length = buf_len(source)
    var d: Doc = doc_open()
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    val indent = doc_widest_indent(f, r, d)
    val () = pending_work_publish(doc_free(d))
in
    indent
end

(* The widest container_indent of the nodes of d from i on. *)
fun widest_container{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    step: PxNat,
    widest: int
): int =
    if i >= n then
        widest
    else
        widest_container(d, n, i + 1, step, max(widest, container_indent(d, i, step)))

(* The text inside four quotes is four steps in: 4 * 10 px, just PX_MAX at a quarter of it per
   step, and cut there when the steps are wider. *)
fun container_cut_fixture(): Nat = let
    var source: Buf = buf_make(64)
    val () = buffer_append_string(source, "> > > > deep\n")
    val length = buf_len(source)
    var d: Doc = doc_open()
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    val n = doc_node_count(d)
    val near = widest_container(d, n, 0, 10, 0)
    val edge = widest_container(d, n, 0, 4194304, 0)
    val far = widest_container(d, n, 0, 16777216, 0)
    val () = pending_work_publish(doc_free(d))
    val () = println!("event=container_indent near=", near, " edge=", edge, " far=", far)
in
    test_miss(ieq(far, PX_MAX_VALUE) andalso ieq(edge, PX_MAX_VALUE) andalso ieq(near, 40))
end

(* A box's indent is the width of the tabs and spaces before it (a tab is four columns), cut at
   PX_MAX however many there are: at this size half a million tabs are wider than that. *)
fun indent_cut_fixture(f: !Font, r: !Rend): Nat = let
    val old = font_get_px(f)
    val () = font_set_px(f, 64)
    val space = font_width(f, r, c_str_ptr(" "), 1)
    val near = tabbed_indent(f, r, 3)
    val far = tabbed_indent(f, r, 500000)
    val () = font_set_px(f, old)
    val () = println!("event=embed_indent space=", space, " near=", near, " far=", far)
in
    test_miss(igt(space, 0) andalso ieq(near, 12 * space) andalso ieq(far, PX_MAX_VALUE))
end
