(* ---- What a link may name ---------------------------------------------------------

   A vault with a note, a folder and a hidden folder, and a note beside the vault. *)
fun selftest_bound_note(pf: !Ingress | root: string, name: string): bool = let
    val path = need_path_in(root, name)
    var body = buf_make(8)
    val () = buffer_append_string(body, "x\n")
    val ok = ingress_told("selftest", ingress_write_file(pf | buf_cstr(path), body))
    val () = buf_free(body)
    val () = buf_free(path)
in
    ok
end

fun selftest_bound_dir(pf: !Ingress | root: string, name: string): bool = let
    val path = need_path_in(root, name)
    val ok = ingress_told("selftest", ingress_mkdir(pf | buffer_c_string(path)))
    val () = buf_free(path)
in
    ok
end

fun selftest_bound_remove_file(pf: !Ingress | root: string, name: string): bool = let
    val path = need_path_in(root, name)
    val ok = ingress_told("selftest", ingress_unlink(pf | buf_cstr(path)))
    val () = buf_free(path)
in
    ok
end

fun selftest_bound_remove_dir(pf: !Ingress | root: string, name: string): bool = let
    val path = need_path_in(root, name)
    val ok = ingress_told("selftest", ingress_rmdir(pf | buffer_c_string(path)))
    val () = buf_free(path)
in
    ok
end

fun link_is_told(a: LinkAnswer): bool =
    case+ a of
    | LinkTold() => true
    | LinkUntold() => false

(* link resolves to expected; an empty expected means the link may not be used. *)
fun selftest_bound_link(pf: !Ingress | vault: !Buf, link: !Buf, expected: !Buf): bool = let
    var full = buf_make(64)
    val told = link_is_told(render_resolve(pf | vault, link, full))
    val refused = buf_len(expected) = 0
    val empty = buf_len(full) = 0
    val same = cstr_same(buffer_c_string(full), buffer_c_string(expected))
    val ok = told andalso (if refused then empty else same)
    val () = buf_free(full)
in
    ok
end

fun selftest_bound_text(s: string): Buf = let
    var b = buf_make(64)
    val () = buffer_append_string(b, s)
in
    b
end

fun selftest_bound_case(pf: !Ingress | vault: !Buf, link: Buf, expected: Buf): bool = let
    val ok = selftest_bound_link(pf | vault, link, expected)
    val () = buf_free(link)
    val () = buf_free(expected)
in
    ok
end

(* A link out of the vault opens no tab and makes no note. *)
fun selftest_bound_click(pf: !Ingress | vault: !Buf): bool = let
    var document: Doc = doc_open()
    val text = "[[../outside]]\n"
    val () = (
        case+ strlen_of(text) of
        | ~StrlenFits(n) => doc_insert(document, c_str_ptr(text), n)
        | ~StrlenTooLong() => ()
    )
    val () = doc_set_caret_move(document, 2)
    val tabs = TCons(document, buf_make(0), buf_make(0), 0LL, TNil())
    var target: int = 0
    var kept: ClosedDocs = ClosedNone()
    var notice = buf_make(0)
    val opened = app_wiki_open(pf | notice, tabs, 0, vault, target, kept)
    val () = buf_free(notice)
    val () = pending_work_publish(closed_docs_free(kept))
    val count = tabs_len(opened)
    val () = pending_work_publish(tabs_free(opened))
in
    target = ~1 andalso count = 1
end

fun selftest_link_bounds(pf: !Ingress | root: string): bool = let
    val made =
        selftest_bound_dir(pf | root, "bounds-vault")
            andalso selftest_bound_dir(pf | root, "bounds-vault/folder")
            andalso selftest_bound_dir(pf | root, "bounds-vault/.hidden")
            andalso selftest_bound_note(pf | root, "bounds-vault/note.md")
            andalso selftest_bound_note(pf | root, "bounds-vault/.hidden/secret.md")
            andalso selftest_bound_note(pf | root, "outside.md")
    val vault = need_path_in(root, "bounds-vault")
    (* inside: by name, through a folder and back, and by the full path *)
    val plain = selftest_bound_case(
        pf | vault,
        selftest_bound_text("note"),
        need_path_in(root, "bounds-vault/note.md")
    )
    val around = selftest_bound_case(
        pf | vault,
        selftest_bound_text("folder/../note"),
        need_path_in(root, "bounds-vault/folder/../note.md")
    )
    val full = selftest_bound_case(
        pf | vault,
        need_path_in(root, "bounds-vault/note.md"),
        need_path_in(root, "bounds-vault/note.md")
    )
    (* not usable: up out of the vault, and a hidden entry *)
    val up =
        selftest_bound_case(pf | vault, selftest_bound_text("../outside"), selftest_bound_text(""))
    val deeper = selftest_bound_case(
        pf | vault,
        selftest_bound_text("folder/../../outside.md"),
        selftest_bound_text("")
    )
    val secret = selftest_bound_case(
        pf | vault,
        selftest_bound_text(".hidden/secret"),
        selftest_bound_text("")
    )
    (* a full path outside is a path from the vault's root: never the file out there *)
    var outside = need_path_in(root, "outside.md")
    var found = buf_make(64)
    val told = link_is_told(render_resolve(pf | vault, outside, found))
    val out_there = cstr_same(buffer_c_string(found), buffer_c_string(outside))
    val kept_in = told andalso not(out_there)
    val () = buf_free(found)
    val () = buf_free(outside)
    val clicked = selftest_bound_click(pf | vault)
    val () = buf_free(vault)
    val removed =
        selftest_bound_remove_file(pf | root, "bounds-vault/note.md")
            andalso selftest_bound_remove_file(pf | root, "bounds-vault/.hidden/secret.md")
            andalso selftest_bound_remove_file(pf | root, "outside.md")
            andalso selftest_bound_remove_dir(pf | root, "bounds-vault/.hidden")
            andalso selftest_bound_remove_dir(pf | root, "bounds-vault/folder")
            andalso selftest_bound_remove_dir(pf | root, "bounds-vault")
    val () = println!(
        "event=link_bounds plain=",
        plain,
        " around=",
        around,
        " full=",
        full,
        " up=",
        up,
        " deeper=",
        deeper,
        " hidden=",
        secret,
        " outside=",
        kept_in,
        " click=",
        clicked
    )
in
    made
        andalso plain
        andalso around
        andalso full
        andalso up
        andalso deeper
        andalso secret
        andalso kept_in
        andalso clicked
        andalso removed
end

fun selftest_embed_navigation(pf: !Ingress | root: string): natLte(1) = let
    var vault = buf_make(cstr_len(root))
    val () = buffer_append_string(vault, root)
    val path = need_path_in(root, "embed-navigation.md")
    var child = buf_make(64)
    val () = buffer_append_string(child, "literal Word\n\n# Word\nbody ^abc\n")
    val written = ingress_told("selftest", ingress_write_file(pf | buf_cstr(path), child))
    val () = buf_free(child)
    var source = buf_make(64)
    val () = buffer_append_string(source, "![[embed-navigation#^abc]]\n")
    var document: Doc = doc_open()
    val length = buf_len(source)
    val () = doc_insert_buf(document, source)
    val () = doc_set_caret_move(document, 0)
    val () = buf_free(source)
    val tabs = TCons(document, buf_make(0), buf_make(0), 0LL, TNil())
    var target: int = 0
    var kept: ClosedDocs = ClosedNone()
    var notice = buf_make(0)
    val opened = app_wiki_open(pf | notice, tabs, 0, vault, target, kept)
    val opened_len = tabs_len(opened)
    val opened_caret = tabs_caret(opened, 1)
    val first =
        target = 1
            andalso opened_len = 2
            andalso (
                case+ strlen_of("literal Word\n\n# Word\n") of
                | ~StrlenFits(n) => (opened_caret = n)
                | ~StrlenTooLong() => false
            )
    val reused = app_wiki_open(pf | notice, opened, 0, vault, target, kept)
    val () = buf_free(notice)
    val () = pending_work_publish(closed_docs_free(kept))
    val reused_len = tabs_len(reused)
    val same = target = 1 andalso reused_len = 2
    val () = pending_work_publish(tabs_free(reused))
    val removed = ingress_told("selftest", ingress_unlink(pf | buf_cstr(path)))
    val () = buf_free(vault)
    val () = buf_free(path)
    val bounded = selftest_link_bounds(pf | root)
in
    if first andalso same andalso written andalso removed andalso bounded then
        1
    else
        0
end
