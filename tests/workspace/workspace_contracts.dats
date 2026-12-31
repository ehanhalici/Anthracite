#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "./../support/test_bytes.hats"
#include "support/test_decoded.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "os/files.sats"
staload "os/process.sats"
#include "support/test_files.hats"
staload "airlock.sats"
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
staload "flag.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "config/conf.sats"
staload "core_runtime/config_io.sats"
staload "data_ast/document/doc.sats"
staload "foundation/work_tally.sats"
staload "core_runtime/work_publish.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/syntax/ast_dump.sats"
staload "data_ast/syntax/ast_verify.sats"
staload "data_ast/parser/block/blk_parse.sats"
staload "data_image/image.sats"
staload "ui_workspace/common/ui_common.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/tabs/ui_tab_history.sats"
staload "ui_workspace/widgets/ui_widgets.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/commands/ui_keymap.sats"
staload "ui_workspace/commands/ui_menu.sats"
staload "ui_workspace/tree/ui_tree.sats"
staload "ui_workspace/application/tree_effects.sats"
staload "ui_workspace/merge/merge3.sats"
staload "win/input.sats"
#include "support/test_events.hats"

macdef TEST_BUFFER_BYTES = 1024
macdef SESSION_FONT_PIXELS = 18
macdef SESSION_DOC_FONT_PIXELS = 72
macdef SESSION_SIDEBAR_PIXELS = 260
macdef DOCUMENT_CASES = 9

datatype Codec =
      Png
    | Bmp
    | Jpeg

fun check(ok: bool): Nat = test_miss(ok)

(* The tab list after a put; these contracts read a refusal off the tab count. *)
fun tabs_of(r: TabsPut): Tabs =
    case+ r of
    | ~TabsPutDone(ts) => ts
    | ~TabsPutReplaced(ts, doc, path) => let
            val () = pending_work_publish(doc_free(doc))
            val () = buf_free(path)
        in
            ts
        end
    | ~TabsPutNone(ts, left) => let
            val () = pending_work_publish(left)
        in
            ts
        end
    | ~TabsPutFull(ts, left) => let
            val () = pending_work_publish(left)
        in
            ts
        end

fun fixture(codec: Codec): Buf =
    case+ codec of
    | Png() => make_png()
    | Bmp() => make_bmp()
    | Jpeg() => make_jpg()

fun decode(codec: Codec, source: !Buf, width: &int >> _, height: &int >> _): Buf =
    case+ codec of
    | Png() => decode_png(source, width, height)
    | Bmp() => decode_bmp(source, width, height)
    | Jpeg() => decode_jpg(source, width, height)

fun fixture_color{n:nat}(pixels: !BufN(n), red: int, green: int, blue: int, tolerance: int): bool =
    if bufn_capacity(pixels) >= 4 then
        ile(abs(bufn_get(pixels, 0) - red), tolerance)
            andalso ile(abs(bufn_get(pixels, 1) - green), tolerance)
            andalso ile(abs(bufn_get(pixels, 2) - blue), tolerance)
            andalso ieq(bufn_get(pixels, 3), 255)
    else
        false

fun fixture_pixels(
    codec: Codec,
    width: int,
    height: int,
    red: int,
    green: int,
    blue: int,
    tolerance: int
): Nat = let
    val source = fixture(codec)
    var actual_width: int = 0
    var actual_height: int = 0
    val pixels = decode(codec, source, actual_width, actual_height)
    val dimensions = ieq(actual_width, width) andalso ieq(actual_height, height)
    val indexed = buf_index_open(pixels)
    val color = fixture_color(indexed, red, green, blue, tolerance)
    val () = buf_free(source)
    val () = bufn_free(indexed)
in
    check(dimensions andalso color)
end

fun reject_empty(codec: Codec): Nat = let
    val source = buf_make(1)
    var width: int = 0
    var height: int = 0
    val pixels = decode(codec, source, width, height)
    val rejected = ieq(width, 0) andalso ieq(height, 0)
    val () = buf_free(pixels)
    val () = buf_free(source)
in
    check(rejected)
end

fun test_resize(root: string): Nat = let
    var path: Buf = buf_make(TEST_BUFFER_BYTES)
    val () = buffer_append_string(path, root)
    val () = buffer_append_string(path, "/fixture.png")
    val source = make_png()
    val written = fs_write_buf(buffer_c_string(path), source, buf_len(source))
    val () = buf_free(source)
    val image = img_open()
    val outcome = img_load(image, text_file_read(buffer_c_string(path)))
    val loaded = img_present(image)
    val resized = img_resize(image, 2, 3)
    val valid = ieq(image_width(image), 2) andalso ieq(image_height(image), 3)
    val rejected = ieq(img_resize(image, 0, 3), 0) andalso ieq(img_resize(image, 2, ~1), 0)
    val retained = ieq(image_width(image), 2) andalso ieq(image_height(image), 3)
    val () = img_free(image)
    val () = buf_free(path)
in
    check(ieq(written, 1)
        andalso ieq(loaded, 1)
        andalso ieq(resized, 1)
        andalso valid
        andalso rejected
        andalso retained)
end

(* Crafted malformed images: a hostile file must be rejected (or decoded
   without stopping the process), never abort the editor. *)
fun put_byte{n:nat}(b: !BufN(n), at: int, v: int): void = let
    val k = airlock_int(at)
in
    if k >= 0 then (
        if k < bufn_capacity(b) then
            bufn_set(b, k, test_byte(v))
        else
            ()
    ) else
        ()
end

fun put4(b: &Buf >> _, at: int, b0: int, b1: int, b2: int, b3: int): void = let
    val () = buf_index_var(b)
    val () = put_byte(b, at, b0)
    val () = put_byte(b, at + 1, b1)
    val () = put_byte(b, at + 2, b2)
    val () = put_byte(b, at + 3, b3)
in
    buf_unindex_var(b)
end

fun crafted_dims(codec: Codec, source: !Buf, expect_w: int, expect_h: int): Nat = let
    var width: int = 7
    var height: int = 7
    val pixels = decode(codec, source, width, height)
    val ok = ieq(width, expect_w) andalso ieq(height, expect_h)
    val () = buf_free(pixels)
in
    check(ok)
end

fun crafted_rejected(codec: Codec, source: !Buf): Nat = crafted_dims(codec, source, 0, 0)

fun png_patched_rejected(at: int, b0: int, b1: int, b2: int, b3: int): Nat = let
    var source: Buf = make_png()
    val () = put4(source, at, b0, b1, b2, b3)
    val r = crafted_rejected(Png(), source)
    val () = buf_free(source)
in
    r
end

fun png_truncated_rejected(len: int): Nat = let
    val source = make_png()
    val sized = buf_set_len_checked(source, airlock_int(len))
    val r =
        if sized then
            crafted_rejected(Png(), source)
        else
            1
    val () = buf_free(source)
in
    r
end

fun png_malformed(): Nat = let
    val huge_chunk = png_patched_rejected(8, 255, 255, 255, 255)
    val huge_dims = png_patched_rejected(16, 0, 1, 0, 0) + png_patched_rejected(20, 0, 1, 0, 0)
    val max_dims =
        png_patched_rejected(16, 255, 255, 255, 255) + png_patched_rejected(20, 255, 255, 255, 255)
    val zero_dim = png_patched_rejected(16, 0, 0, 0, 0) + png_patched_rejected(20, 0, 0, 0, 0)
    val over_dim = png_patched_rejected(16, 0, 0, 32, 1)
    val bad_zlib = png_patched_rejected(41, 121, 156, 99, 224)
    val bad_block = png_patched_rejected(43, 7, 0, 0, 0)
    val truncated = png_truncated_rejected(45) + png_truncated_rejected(10)
in
    (huge_chunk + huge_dims) + (max_dims + zero_dim) + over_dim + bad_zlib + bad_block + truncated
end

fun bmp_patched(
    at: int,
    b0: int,
    b1: int,
    b2: int,
    b3: int,
    expect_w: int,
    expect_h: int
): Nat = let
    var source: Buf = make_bmp()
    val () = put4(source, at, b0, b1, b2, b3)
    val r = crafted_dims(Bmp(), source, expect_w, expect_h)
    val () = buf_free(source)
in
    r
end

fun bmp_offset_beyond_file(): Nat = let
    var source: Buf = make_bmp()
    val () = put4(source, 10, 255, 255, 255, 127)
    var width: int = 7
    var height: int = 7
    val pixels = decode(Bmp(), source, width, height)
    val ok = (ieq(width, 2) andalso ieq(height, 1)) orelse (ieq(width, 0) andalso ieq(height, 0))
    val () = buf_free(pixels)
    val () = buf_free(source)
in
    check(ok)
end

fun bmp_truncated(): Nat = let
    var source: Buf = buf_make(2)
    val () = buf_push(source, 66)
    val () = buf_push(source, 77)
    val r = crafted_rejected(Bmp(), source)
    val () = buf_free(source)
in
    r
end

fun bmp_malformed(): Nat = let
    val top_down = bmp_patched(22, 255, 255, 255, 255, 2, 1)
    val huge_w = bmp_patched(18, 255, 255, 255, 127, 0, 0)
    val min_h = bmp_patched(22, 0, 0, 0, 128, 0, 0)
    val negative_off = bmp_patched(10, 255, 255, 255, 255, 0, 0)
    val zero_w = bmp_patched(18, 0, 0, 0, 0, 0, 0)
in
    (top_down + huge_w + min_h)
        + (negative_off + zero_w)
        + bmp_offset_beyond_file()
        + bmp_truncated()
end

fun images(root: string): Nat = let
    val png = fixture_pixels(Png(), 1, 1, 10, 20, 30, 0)
    val bmp = fixture_pixels(Bmp(), 2, 1, 10, 20, 30, 0)
    val jpeg = fixture_pixels(Jpeg(), 8, 8, 40, 90, 140, 30)
    val malformed = reject_empty(Png()) + reject_empty(Bmp()) + reject_empty(Jpeg())
in
    (png + bmp) + jpeg + malformed + (png_malformed() + bmp_malformed()) + test_resize(root)
end

fun session_tab(name: string, scroll: DocY, rest: Tabs): Tabs = let
    var path: Buf = buf_make(TEST_BUFFER_BYTES)
    val () = buffer_append_string(path, name)
in
    tabs_of(tabs_append(rest, doc_open(), path, buf_make(0), scroll))
end

(* Two tabs (the second in the right pane), so the saved indices are checked against them. The
   second is scrolled further than the session file holds. *)
fun save_session(pf: !Ingress | vault: string): void = let
    val () = config_set_active_vault(pf | vault)
    var panes: Buf = buf_make(4)
    val () = buf_push(panes, 0)
    val () = buf_push(panes, 1)
    var directories: Buf = buf_make(TEST_BUFFER_BYTES)
    val tabs: Tabs = session_tab("b.md", 5000000000LL, session_tab("a.md", 7LL, TNil()))
    val () = buffer_append_string(directories, "folder\n")
    val () = config_save_session(
        pf | vault,
        @{
            font_px = SESSION_FONT_PIXELS,
            doc_font_px = SESSION_DOC_FONT_PIXELS,
            viewmode = ViewEdit(),
            split = On(),
            active = 0,
            righti = 1,
            side_open = On(),
            sidew = SESSION_SIDEBAR_PIXELS
        },
        panes,
        directories,
        tabs
    )
    val () = pending_work_publish(tabs_free(tabs))
    val () = buf_free(panes)
in
    buf_free(directories)
end

fun tab_count{n:nat} .<n>. (ts: !SessionTabs(n), acc: int): int =
    case+ ts of
      STabsNil() => acc
    | STabsCons(p, _, sc, pn, rest) => tab_count(rest, acc + 1)

(* The scrolls save_session stored: kept as they were, the one past an int as the greatest int. *)
fun tab_scrolls_ok{n:nat}(ts: !SessionTabs(n)): bool =
    case+ ts of
    | STabsNil() => false
    | STabsCons(_, _, first, _, rest) => (
            case+ rest of
            | STabsNil() => false
            | STabsCons(_, _, second, _, _) => first = 7LL andalso second = 2147483647LL
        )

fun session_ok(s: !Session): bool =
    case+ s of
    | SessionOf(
        pixels,
        doc_pixels,
        view,
        split,
        sidebar,
        width,
        active,
        right,
        tabs,
        directories
    ) => let
            val active_ok = (
                case+ active of
                  Some_vt(i) => ieq(i, 0)
                | None_vt() => false
            ): bool
            val right_ok = (
                case+ right of
                  Some_vt(i) => ieq(i, 1)
                | None_vt() => false
            ): bool
            val tabs_ok = ieq(tab_count(tabs, 0), 2) andalso tab_scrolls_ok(tabs)
        in
            ieq(pixels, SESSION_FONT_PIXELS)
                andalso ieq(doc_pixels, SESSION_DOC_FONT_PIXELS)
                andalso is_view_edit(view)
                andalso split
                andalso active_ok
                andalso right_ok
                andalso sidebar
                andalso ieq(width, SESSION_SIDEBAR_PIXELS)
                andalso tabs_ok
                andalso ieq(c_strcmp(buffer_c_string(directories), "folder\n"), 0)
        end

fun load_session(pf: !Ingress | vault: string): Nat = let
    val s = config_load_session(pf | vault)
    val ok = session_ok(s)
    val () = session_free(s)
in
    check(ok)
end

fun check_md_strip_one(input: string, expected: string): Nat = let
    var src = buf_make(64);
    var out = buf_make(64)
    val () = buffer_append_string(src, input)
    val () = base_name_no_md(src, out)
    val ok = ieq(c_strcmp(buffer_c_string(out), expected), 0)
    val () = buf_free(src);
    val () = buf_free(out)
in
    check(ok)
end

fun same_action(a: ContextAction, b: ContextAction): bool = let
    val same = ieq(context_action_code(a), context_action_code(b))
    val () = context_action_free(a)
    val () = context_action_free(b)
in
    same
end

fun is_ctx_copy(a: ContextAction): bool = same_action(a, CtxClip(ClipCopy()))

fun is_ctx_sel_all(a: ContextAction): bool = same_action(a, CtxClip(ClipSelectAll()))

fun is_ctx_new_note(a: ContextAction): bool = same_action(a, CtxTree(TreeActNewNote()))

fun is_ctx_new_dir(a: ContextAction): bool = same_action(a, CtxTree(TreeActNewDir()))

fun is_ctx_hl(a: ContextAction): bool = same_action(a, CtxWrap(WrapHighlight()))

fun hit_all_root_m{n,m,j:nat | m + j == n; n <= MENU_ROWS_MAX} .<m>. (
    rem: int(m),
    mv: MenuVariantOf(n),
    i: int(j),
    rows: MenuRows
): bool =
    if rem = 0 then
        true
    else let
        val ry = 20 + menu_var_row_y(mv, i, rows)
        val mid_y = ry + (menu_row_h(rows) / 2)
    in
        if ieq(menu_hit_root(mv, 20, 20, 260, 40, mid_y, rows), i) then
            hit_all_root_m(rem - 1, mv, i + 1, rows)
        else
            false
    end

fun hit_all_sub_m{n,m,j:nat | m + j == n; n <= MENU_ROWS_MAX} .<m>. (
    rem: int(m),
    sub: SubmenuOf(n),
    i: int(j),
    rows: MenuRows
): bool =
    if rem = 0 then
        true
    else let
        val ry = 30 + menu_sub_row_y(sub, i, rows)
        val mid_y = ry + (menu_row_h(rows) / 2)
    in
        if ieq(menu_hit_sub(sub, 30, 30, 240, 50, mid_y, rows), i) then
            hit_all_sub_m(rem - 1, sub, i + 1, rows)
        else
            false
    end

(* Every row is hit in its middle, and the menu holds them all, whether for a mouse or for a finger. *)
fun menu_rows_ok(rows: MenuRows): bool =
    hit_all_root_m(menu_var_count(MenuVarEditText), MenuVarEditText, 0, rows)
        andalso hit_all_root_m(menu_var_count(MenuVarTreeItem), MenuVarTreeItem, 0, rows)
        andalso hit_all_sub_m(menu_sub_count(SubParagraph), SubParagraph, 0, rows)
        andalso igt(menu_var_height(MenuVarEditText, rows), 10 * menu_row_h(rows))
        andalso igt(menu_sub_height(SubParagraph, rows), 9 * menu_row_h(rows))

fun menu_contract_checks(): Nat = let
    val counts_ok =
        ieq(menu_var_count(MenuVarEditText), 10)
            andalso ieq(menu_var_count(MenuVarImage), 3)
            andalso ieq(menu_var_count(MenuVarReadText), 2)
            andalso ieq(menu_var_count(MenuVarTreeItem), 5)
            andalso ieq(menu_var_count(MenuVarTreeEmpty), 2)
            andalso ieq(menu_sub_count(SubNone), 0)
            andalso ieq(menu_sub_count(SubFormat), 4)
            andalso ieq(menu_sub_count(SubParagraph), 9)
            andalso ieq(menu_sub_count(SubInsert), 6)
    val read_ok =
        is_ctx_copy(menu_var_action(MenuVarReadText, 0))
            andalso is_ctx_sel_all(menu_var_action(MenuVarReadText, 1))
    val empty_ok =
        is_ctx_new_note(menu_var_action(MenuVarTreeEmpty, 0))
            andalso is_ctx_new_dir(menu_var_action(MenuVarTreeEmpty, 1))
    val hl_ok =
        is_ctx_hl(menu_sub_action(SubFormat, 3))
            andalso ieq(c_strcmp(menu_sub_label(SubFormat, 3), "Vurgula"), 0)
    val hit_ok =
        menu_rows_ok(RowsForMouse())
            andalso menu_rows_ok(RowsForFinger())
            andalso ieq(menu_row_h(RowsForFinger()), UI_TOUCH_SIZE)
in
    check(counts_ok andalso read_ok andalso empty_ok andalso hl_ok andalso hit_ok)
end

fun make_child_path(base: string, tail: string): Buf = let
    var b = buf_make(128)
    val () = buffer_append_string(b, base)
    val () = buffer_append_string(b, "/")
    val () = buffer_append_string(b, tail)
in
    b
end

fun check_dup_file(pf: !Ingress | vs: string, out_file: &Buf >> Buf): bool = let
    val note = make_child_path(vs, "note.md")
    val body = "merhaba\n"
    val _ = fs_atomic_write(buffer_c_string(note), c_str_ptr(body), 8)
    val dup_ok = app_do_duplicate(pf | note, false, out_file)
    val name_ok = ends(out_file, "note 1.md")
    val sz_ok = ieq(fs_size(buffer_c_string(out_file)), 8)
    val () = buf_free(note)
in
    dup_ok andalso name_ok andalso sz_ok
end

fun check_dup_dir(pf: !Ingress | vs: string, out_dir: &Buf >> Buf): bool = let
    val fdir = make_child_path(vs, "folder")
    val sub = make_child_path(vs, "folder/sub")
    val _ = fs_mkdir(buffer_c_string(fdir))
    val _ = fs_mkdir(buffer_c_string(sub))
    val nested = make_child_path(vs, "folder/sub/a.md")
    val _ = fs_atomic_write(buffer_c_string(nested), c_str_ptr("nested\n"), 7)
    val dup_ok = app_do_duplicate(pf | fdir, true, out_dir)
    val copied = make_child_path(buffer_c_string(out_dir), "sub/a.md")
    val child_ok =
        ieq(fs_exists(buffer_c_string(copied)), 1) andalso ieq(fs_size(buffer_c_string(copied)), 7)
    val () = (buf_free(fdir); buf_free(sub); buf_free(nested); buf_free(copied))
in
    dup_ok andalso child_ok
end

fun check_delete_guards(
    pf: !Ingress | v: !Buf,
    vs: string,
    out_dir: !Buf,
    out_file: !Buf
): bool = let
    val v_copy = buffer_clone(v)
    val ref_root = not(app_do_delete_in_vault(pf | v, v_copy, true))
    val dir_kept = ieq(fs_isdir(vs), 1)
    val esc = make_child_path(vs, "../escape")
    val ref_esc = not(app_do_delete_in_vault(pf | v, esc, false))
    val del_d = app_do_delete_in_vault(pf | v, out_dir, true)
    val d_gone = ieq(fs_exists(buffer_c_string(out_dir)), 0)
    val del_f = app_do_delete_in_vault(pf | v, out_file, false)
    val f_gone = ieq(fs_exists(buffer_c_string(out_file)), 0)
    val () = (buf_free(v_copy); buf_free(esc))
in
    ref_root
        andalso dir_kept
        andalso ref_esc
        andalso del_d
        andalso d_gone
        andalso del_f
        andalso f_gone
end

fun do_rn_str(pf: !Ingress | old: !Buf, raw: string, out_p: &Buf >> Buf): bool = let
    var nb = buf_make(32)
    val () = buffer_append_string(nb, raw)
    val ok = app_do_rename_resolved(pf | old, nb, out_p)
    val () = buf_free(nb)
in
    ok
end

fun tree_rename_contracts(pf: !Ingress | v: !Buf, vs: string): bool = let
    val n0 = make_child_path(vs, "rn_init.md")
    val _ = fs_atomic_write(buffer_c_string(n0), c_str_ptr("abc\n"), 4)
    var p1 = buf_make(128)
    var p2 = buf_make(128)
    var p3 = buf_make(128)
    var p_empty = buf_make(128)
    var p_ws = buf_make(128)
    val ok1 = do_rn_str(pf | n0, "renamed", p1)
    val e1a = ends(p1, "renamed.md")
    val e1b = ieq(fs_exists(buffer_c_string(p1)), 1)
    val ok2 = do_rn_str(pf | p1, "v1.2", p2)
    val e2a = ends(p2, "v1.2.md")
    val e2b = ieq(fs_exists(buffer_c_string(p2)), 1)
    val ok3 = do_rn_str(pf | p2, "final.md", p3)
    val e3a = ends(p3, "final.md")
    val e3b = not(ends(p3, ".md.md"))
    val e3c = ieq(fs_exists(buffer_c_string(p3)), 1)
    val emp1 = not(do_rn_str(pf | p3, "", p_empty))
    val emp2 = not(do_rn_str(pf | p3, "   ", p_ws))
    val kept = ieq(fs_exists(buffer_c_string(p3)), 1)
    val c1 = app_do_delete_in_vault(pf | v, p3, false)
    val dA = make_child_path(vs, "dirA")
    val _ = fs_mkdir(buffer_c_string(dA))
    var dB = buf_make(128)
    val okd = do_rn_str(pf | dA, "dirB", dB)
    val eda = ends(dB, "dirB")
    val edb = not(ends(dB, ".md"))
    val edc = ieq(fs_isdir(buffer_c_string(dB)), 1)
    val cd = app_do_delete_in_vault(pf | v, dB, true)
    val () =
        (
            buf_free(n0);
            buf_free(p1);
            buf_free(p2);
            buf_free(p3);
            buf_free(p_empty);
            buf_free(p_ws);
            buf_free(dA);
            buf_free(dB)
        )
in
    ok1
        andalso e1a
        andalso e1b
        andalso ok2
        andalso e2a
        andalso e2b
        andalso ok3
        andalso e3a
        andalso e3b
        andalso e3c
        andalso emp1
        andalso emp2
        andalso kept
        andalso c1
        andalso okd
        andalso eda
        andalso edb
        andalso edc
        andalso cd
end

fun tree_dup_delete_contracts(pf: !Ingress | root: string): Nat = let
    val v = make_child_path(root, "dup_vault")
    val _ = fs_mkdir(buffer_c_string(v))
    val vs = buffer_c_string(v)
    var out_file = buf_make(128)
    var out_dir = buf_make(128)
    val ok_f = check_dup_file(pf | vs, out_file)
    val ok_d = check_dup_dir(pf | vs, out_dir)
    val ok_del = check_delete_guards(pf | v, vs, out_dir, out_file)
    val ok_rn = tree_rename_contracts(pf | v, vs)
    val () = (buf_free(v); buf_free(out_file); buf_free(out_dir))
in
    check(ok_f andalso ok_d andalso ok_del andalso ok_rn)
end

(* ---- The file tree's order ---- *)

datavtype Scanned =
    ScannedOf of (Buf, Buf, int)

fun scanned_free(x: Scanned): void = let
    val+ ~ScannedOf(meta, text, _) = x
    val () = buf_free(meta)
in
    buf_free(text)
end

fun scan_sorted(pf: !Ingress | v: !Buf, sort: TreeSort): Scanned = let
    var meta: Buf = buf_make(64)
    var text: Buf = buf_make(64)
    var n: int = 0
    val () = tree_cover_free(app_tree_scan(pf | v, 0, meta, text, n, sort))
in
    ScannedOf(meta, text, n)
end

(* Row i of the scan is the entry whose path ends in tail. *)
fun row_is{m:nat}(x: !Scanned, i: Nat, tail: string(m)): bool =
    case+ x of
    | @ScannedOf(meta, text, n) => let
            var path: Buf = buf_make(256)
            val read = (
                case+ row_path(text, meta, i, path) of
                | RowPathRead() => true
                | RowPathNone() => false
                | RowPathBroken() => false
            ): bool
            val ok = ilt(i, n) andalso read andalso ends(path, tail)
            val () = buf_free(path)
            prval () = fold@(x)
        in
            ok
        end

fun row_count(x: !Scanned): int =
    case+ x of
    | ScannedOf(_, _, n) => n

fun touch_in(pf: !Ingress | vs: string, tail: string): void = let
    val p = make_child_path(vs, tail)
    val _ = fs_atomic_write(buffer_c_string(p), c_str_ptr("abc\n"), 4)
    val () = buf_free(p)
in
    (* later than the file system's timestamp granularity *)
    ingress_pause(pf | 30000)
end

fun dir_in(vs: string, tail: string): void = let
    val p = make_child_path(vs, tail)
    val _ = fs_mkdir(buffer_c_string(p))
in
    buf_free(p)
end

(* Directories first in every order; names by the Turkish alphabet, digit runs by value. *)
fun tree_order_by_name(pf: !Ingress | v: !Buf): bool = let
    val up = scan_sorted(pf | v, SortNameAsc)
    val ok_up =
        ieq(row_count(up), 9)
            andalso row_is(up, 0, "/alfa")
            andalso row_is(up, 1, "/alfa/inner.md")
            andalso row_is(up, 2, "/Zeta")
            andalso row_is(up, 3, "/a2.md")
            andalso row_is(up, 4, "/a10.md")
            andalso row_is(up, 5, "/b.md")
            andalso row_is(up, 6, "/Çay.md")
            andalso row_is(up, 7, "/dal.md")
            andalso row_is(up, 8, "/zeytin.md")
    val () = scanned_free(up)
    val down = scan_sorted(pf | v, SortNameDesc)
    val ok_down =
        row_is(down, 0, "/Zeta")
            andalso row_is(down, 1, "/alfa")
            andalso row_is(down, 2, "/alfa/inner.md")
            andalso row_is(down, 3, "/zeytin.md")
            andalso row_is(down, 8, "/a2.md")
    val () = scanned_free(down)
in
    ok_up andalso ok_down
end

(* The files were written in the order zeytin, dal, Çay, b, a10, a2: newest first is the
   reverse. Both directories stay above them. *)
fun tree_order_by_time(pf: !Ingress | v: !Buf, newest: TreeSort, oldest: TreeSort): bool = let
    val down = scan_sorted(pf | v, newest)
    val ok_new =
        row_is(down, 3, "/a2.md")
            andalso row_is(down, 4, "/a10.md")
            andalso row_is(down, 8, "/zeytin.md")
    val () = scanned_free(down)
    val up = scan_sorted(pf | v, oldest)
    val ok_old =
        row_is(up, 3, "/zeytin.md") andalso row_is(up, 4, "/dal.md") andalso row_is(up, 8, "/a2.md")
    val () = scanned_free(up)
in
    ok_new andalso ok_old
end

(* A new note with the name of an existing one leaves it as it is. *)
fun tree_create_keeps(pf: !Ingress | v: !Buf): bool = let
    var name: Buf = buf_make(16)
    val () = buffer_append_string(name, "dal")
    var made: Buf = buf_make(256)
    val named = app_do_create(pf | v, name, false, made)
    val ok = named andalso ends(made, "/dal.md") andalso ieq(fs_size(buffer_c_string(made)), 4)
    val () = buf_free(name)
    val () = buf_free(made)
in
    ok
end

(* One physical save of a note, as the editor does it. *)
fun save_note(pf: !Ingress | vs: string, tail: string): bool = let
    val p = make_child_path(vs, tail)
    var body: Buf = buf_make(16)
    val () = buffer_append_string(body, "saved\n")
    val ok = ingress_told(
        "selftest",
        answer_written(ingress_answer(pf | NeedWrite(WriteNotePhysical(), need_path_of(p), body)))
    )
    val () = buf_free(p)
    val () = ingress_pause(pf | 30000)
in
    ok
end

(* The oldest note, saved twice, is the newest by change and still the oldest by creation. *)
(* Whether a creation time that is set is the one that is read from then on. Wine takes one and keeps its own, so the
   order by creation cannot outlive a save there; Windows and the systems with a record of their own keep it. *)
#if defined(ANTHRACITE_OS_WIN)
#then
fun creation_time_stays(root: string): bool = let
    val path = make_child_path(root, "born.md")
    val name = buffer_c_string(path)
    val _ = fs_atomic_write(name, c_str_ptr("x"), 1)
    val () = effect_free(keep_birth_time(name, 1000000000LL, 0))
    var seconds: llint = 0LL
    var nanoseconds: SubSecond = 0
    val known = birth_time(name, seconds, nanoseconds)
    val () = buf_free(path)
in
    known andalso seconds = 1000000000LL
end

#else
fun creation_time_stays(root: string): bool = true

#endif

fun tree_creation_survives_saves(pf: !Ingress | v: !Buf, vs: string): bool = let
    val first = save_note(pf | vs, "zeytin.md")
    val second = save_note(pf | vs, "zeytin.md")
    val changed = scan_sorted(pf | v, SortModifiedNew)
    val ok_changed = row_is(changed, 3, "/zeytin.md")
    val () = scanned_free(changed)
    val ok_born = tree_order_by_time(pf | v, SortCreatedNew, SortCreatedOld)
in
    first andalso second andalso ok_changed andalso ok_born
end

fun tree_order_contracts(pf: !Ingress | root: string): Nat = let
    val v = make_child_path(root, "order_vault")
    val _ = fs_mkdir(buffer_c_string(v))
    val vs = buffer_c_string(v)
    val () = dir_in(vs, "Zeta")
    val () = dir_in(vs, "alfa")
    val () = touch_in(pf | vs, "alfa/inner.md")
    val () = touch_in(pf | vs, "zeytin.md")
    val () = touch_in(pf | vs, "dal.md")
    val () = touch_in(pf | vs, "Çay.md")
    val () = touch_in(pf | vs, "b.md")
    val () = touch_in(pf | vs, "a10.md")
    val () = touch_in(pf | vs, "a2.md")
    val by_name = tree_order_by_name(pf | v)
    val by_change = tree_order_by_time(pf | v, SortModifiedNew, SortModifiedOld)
    val by_birth = tree_order_by_time(pf | v, SortCreatedNew, SortCreatedOld)
    val kept = tree_create_keeps(pf | v)
    val asked = creation_time_stays(root)
    val survives = (
        if asked then
            tree_creation_survives_saves(pf | v, vs)
        else
            true
    ): bool
    val () =
        if asked then
            ()
        else
            println!(
                "event=tree_order_contracts case=saved status=not_asked reason=no_settable_creation_time"
            )
    val () = println!(
        "event=tree_order_contracts name=",
        by_name,
        " modified=",
        by_change,
        " created=",
        by_birth,
        " kept=",
        kept,
        " saved=",
        survives
    )
    val () = buf_free(v)
in
    check(by_name andalso by_change andalso by_birth andalso kept andalso survives)
end

(* A prefs file with numbers that do not fit or are not numbers is rejected (logged):
   the font size falls back to its default, the document size follows it, the sidebar
   width keeps the session's value. Its font_path key (an earlier version's) is not read. *)
fun prefs_ok(s: !Session): bool =
    case+ s of
    | SessionOf(
        pixels,
        doc_pixels,
        view,
        split,
        sidebar,
        width,
        active,
        right,
        tabs,
        directories
    ) =>
        ieq(pixels, SESSION_FONT_PIXELS)
            andalso ieq(doc_pixels, SESSION_FONT_PIXELS)
            andalso ieq(width, 240)

(* b doubled k times. *)
fun doubled{k:nat} .<k>. (left: int(k), b: Buf): Buf =
    if left = 0 then
        b
    else let
        var twice: Buf = buf_make(TEST_BUFFER_BYTES)
        val n = buf_len(b)
        val () = buf_append(twice, buf_ptr(b), n)
        val () = buf_append(twice, buf_ptr(b), n)
        val () = buf_free(b)
    in
        doubled(left - 1, twice)
    end

fun prefs_saved(pf: !Ingress | path: string): int = let
    val () = config_save_prefs(pf | 21, 44, 310, SortNameAsc, run_prefs_default())
in
    file_size(path)
end

(* A config.json the session could not read (here: past the size limit) is not replaced by a save;
   one it can read is. *)
fun prefs_kept_contracts(pf: !Ingress | ): Nat = let
    var base: Buf = buf_make(TEST_BUFFER_BYTES)
    val ok_dir = ingress_told("selftest", ingress_config_dir(pf | base))
    val () = buffer_append_string(base, "/config.json")
    val path = buffer_c_string(base)
    var seed: Buf = buf_make(TEST_BUFFER_BYTES)
    val () = buffer_append_string(seed, "{\"font_px\": 22}\n")
    val small = ingress_told("selftest", ingress_write_file(pf | path, seed))
    val replaced = ine(prefs_saved(pf | path), buf_len(seed))
    val big = doubled(20, seed)
    val size = buf_len(big)
    val written = ingress_told("selftest", ingress_write_file(pf | path, big))
    val kept = ieq(prefs_saved(pf | path), size)
    val () = buf_free(big)
    val () = buf_free(base)
in
    check(ok_dir andalso small andalso replaced) + check(written andalso kept)
end

fun prefs_reject_contracts(pf: !Ingress | ): Nat = let
    var base: Buf = buf_make(TEST_BUFFER_BYTES)
    val ok_dir = ingress_told("selftest", ingress_config_dir(pf | base))
    val () = buffer_append_string(base, "/config.json")
    var body = buf_make(TEST_BUFFER_BYTES)
    val () = buffer_append_string(
        body,
        "{\"font_path\": \"x.ttf\", \"font_px\": 99999999999, \"doc_font_px\": abc, \"sidebar_width\": -}"
    )
    val blen = buf_len(body)
    val written = fs_write_buf(buffer_c_string(base), body, blen)
    var s = session_missing()
    val loaded = (
        case+ config_load_prefs(pf | s) of
        | ~PrefsLoaded() => true
        | ~PrefsLacking(_) => false
    ): bool
    val fields = prefs_ok(s)
    val good = ok_dir andalso ieq(written, 1) andalso loaded andalso fields
    val () = session_free(s)
    val () = buf_free(base)
    val () = buf_free(body)
in
    check(good)
end

fun configuration(pf: !Ingress | root: string): Nat = let
    val () = save_session(pf | root)
    val selected = (
        case+ config_active_vault(pf | ) of
        | ~VaultNamed(active) => let
                val same = ieq(c_strcmp(buffer_c_string(active), root), 0)
                val () = buf_free(active)
            in
                same
            end
        | ~VaultNotNamed(_) => false
    ): bool
    val strip_err =
        check_md_strip_one("/a/din/mini vird.md", "mini vird")
            + check_md_strip_one("/a/din/not.MD", "not")
            + check_md_strip_one("/a/din/resim.png", "resim.png")
            + check_md_strip_one("/a/din/.md", ".md")
    val ui_err =
        menu_contract_checks()
            + tree_dup_delete_contracts(pf | root)
            + tree_order_contracts(pf | root)
in
    prefs_kept_contracts(pf | )
        + prefs_reject_contracts(pf | )
        + check(selected)
        + load_session(pf | root)
        + strip_err
        + ui_err
end

fun document_case(index: int): string =
    if ieq(index, 0) then
        ""
    else if ieq(index, 1) then
        "alpha\nbeta\n"
    else if ieq(index, 2) then
        "# Baslik\nTurkce İı\n"
    else if ieq(index, 3) then
        "- Ana\n  - Alt\n- Son\n"
    else if ieq(index, 4) then
        "```text\n# kod\n```\n"
    else if ieq(index, 5) then
        "[baglanti](hedef) ve **vurgu**\n"
    else if ieq(index, 6) then
        "é 🙂\n"
    else if ieq(index, 7) then
        "| a | b |\n|---|---|\n| 1 | 2 |\n"
    else
        "1. bir\n2) iki\n   3. [ ] uc\n10. on\n2024.yil\n"

fun insert_bytes{remaining:nat} .<remaining>. (
    remaining: int(remaining),
    document: &Doc >> Doc,
    text: string,
    index: int
): void =
    if remaining > 0 then let
        val byte = bufn_make(1)
        val () = bufn_set(byte, 0, cstr_byte(text, index))
        val () = doc_insert(document, bufn_ptr(byte), 1)
        val () = bufn_free(byte)
    in
        insert_bytes(remaining - 1, document, text, index + 1)
    end else
        ()

fun insert_checked(text: string, document: &Doc >> Doc): void = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val n = (
        case+ strlen_of(text) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
in
    insert_bytes(n, document, text, 0)
end

fun compare_document(text: string): Nat = let
    var incremental: Doc = doc_open()
    var reference: Doc = doc_open()
    val () = insert_checked(text, incremental)
    val () = (
        case+ strlen_of(text) of
        | ~StrlenFits(n) => doc_insert(reference, c_str_ptr(text), n)
        | ~StrlenTooLong() => ()
    )
    val () = ast_parse_all(reference)
    var actual: Buf = buf_make(TEST_BUFFER_BYTES)
    var expected: Buf = buf_make(TEST_BUFFER_BYTES)
    val () = ast_dump(incremental, actual)
    val () = ast_dump(reference, expected)
    val ok =
        buffer_equal_from(actual, expected, 0)
            andalso ieq(ast_verify(incremental), 0)
            andalso ieq(ast_verify(reference), 0)
    val () =
        if ok then
            ()
        else
            println!(
                "event=document_mismatch source=",
                text,
                " incremental=",
                buffer_c_string(actual),
                " reference=",
                buffer_c_string(expected)
            )
    val () = buf_free(actual)
    val () = buf_free(expected)
    val () = pending_work_publish(doc_free(incremental))
    val () = pending_work_publish(doc_free(reference))
in
    check(ok)
end

fun undo_crash_regression(): Nat = let
    var doc: Doc = doc_open()
    val text = "first line\nsecond line\nthird line\n"
    val () = (
        case+ strlen_of(text) of
        | ~StrlenFits(n) => doc_insert(doc, c_str_ptr(text), n)
        | ~StrlenTooLong() => ()
    )
    val () = doc_insert(doc, c_str_ptr("extra\n"), 6)
    val () = doc_undo(doc)
    val () = doc_undo(doc)
    val () = doc_undo(doc)
    val () = doc_redo(doc)
    val () = doc_redo(doc)
    val ok1 = ieq(ast_verify(doc), 0) andalso igt(doc_text_len(doc), 0)
    val () = pending_work_publish(doc_free(doc))
in
    check(ok1)
end

(* ---- The context menu's cut (BUG-048) ---- *)
(* exec_cut (context_menu_actions.hats) copies the selection, then runs CMD_CUT on the tab: it
   deletes the selection the way Ctrl+X does, as one undo step that redo repeats, and asks the
   view to follow the caret. Without a selection the text stays and the clipboard is empty. *)
macdef CUT_TEXT = "alpha line one\nbeta\n"
macdef CUT_LEFT = "\nbeta\n"
macdef CUT_SELECTED = "alpha line one"

fun cut_tab(): Tabs = let
    var d: Doc = doc_open()
    val () = (
        case+ strlen_of(CUT_TEXT) of
        | ~StrlenFits(n) => doc_insert(d, c_str_ptr(CUT_TEXT), n)
        | ~StrlenTooLong() => ()
    )
in
    tabs_of(tabs_append(TNil(), d, buf_make(0), buf_make(0), 0LL))
end

fun buf_is(b: !Buf, want: string): bool = let
    var w = buf_make(TEST_BUFFER_BYTES)
    val () = buffer_append_string(w, want)
    val same = buffer_equal_from(b, w, 0)
    val () = buf_free(w)
in
    same
end

fun tab_text_is{n:nat}(ts: !TabList(n), want: string): bool =
    case+ ts of
    | TNil() => false
    | TCons(d, _, _, _, _) => let
            var w = buf_make(TEST_BUFFER_BYTES)
            val () = buffer_append_string(w, want)
            val same = doc_text_equals(d, w)
            val () = buf_free(w)
        in
            same
        end

fun tab_follows{n:nat}(ts: !TabList(n)): bool =
    case+ ts of
    | TNil() => false
    | TCons(d, _, _, _, _) => doc_take_follow(d)

(* The menu's cut as exec_cut runs it on tab 0. *)
fun menu_cut(ts: Tabs, clip: &Buf >> _): Tabs = let
    val () = tabs_copy(ts, 0, clip)
in
    tabs_cmd(ts, 0, CMD_CUT)
end

fun report_cut(name: string, ok: bool): Nat = let
    val () =
        if ok then
            ()
        else
            println!("event=menu_cut_failure case=", name)
in
    check(ok)
end

fun menu_cut_selection(): Nat = let
    var clip = buf_make(TEST_BUFFER_BYTES)
    val ts0 = tabs_cmd(tabs_set_caret(cut_tab(), 0, 0), 0, CMD_SELECT_LINE_END)
    val _ = tab_follows(ts0) (* the selection's own follow request is taken first *)
    val ts1 = menu_cut(ts0, clip)
    val copied = buf_is(clip, CUT_SELECTED)
    val cut =
        report_cut("selection", tab_text_is(ts1, CUT_LEFT) andalso copied andalso tab_follows(ts1))
    val ts2 = tabs_cmd(ts1, 0, CMD_UNDO)
    val undone = report_cut("undo", tab_text_is(ts2, CUT_TEXT))
    val ts3 = tabs_cmd(ts2, 0, CMD_REDO)
    val redone = report_cut("redo", tab_text_is(ts3, CUT_LEFT))
    val () = pending_work_publish(tabs_free(ts3))
    val () = buf_free(clip)
in
    cut + undone + redone
end

fun menu_cut_no_selection(): Nat = let
    var clip = buf_make(TEST_BUFFER_BYTES)
    val () = buffer_append_string(clip, "old")
    val ts1 = menu_cut(tabs_set_caret(cut_tab(), 0, 3), clip)
    val emptied = buf_is(clip, "")
    val kept = report_cut("no_selection", tab_text_is(ts1, CUT_TEXT) andalso emptied)
    val () = pending_work_publish(tabs_free(ts1))
    val () = buf_free(clip)
in
    kept
end

fun menu_cut_contracts(): Nat = menu_cut_selection() + menu_cut_no_selection()

fun documents{remaining:nat} .<remaining>. (remaining: int(remaining), index: int, acc: Nat): Nat =
    if remaining > 0 then
        documents(remaining - 1, index + 1, acc + compare_document(document_case(index)))
    else
        acc + undo_crash_regression() + menu_cut_contracts()

(* A letter key is its lower-case byte. *)
macdef TEST_KEY_G = 103
macdef TEST_KEY_S = 115
macdef TEST_KEY_X = 120
macdef TEST_KEY_Z = 122

fun check_chord_flow(km: !Keymap): Nat = let
    var ca = Off: Toggle;
    var cm: KmMods = 0
    var ck: KmKey = 0
    val kz = TEST_KEY_Z;
    val kx = TEST_KEY_X
    val ks = TEST_KEY_S;
    val kg = TEST_KEY_G
    val c_def = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, kz, On)
    val c_pre = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, kx, On)
    val on1 = is_cmd(c_pre, CMD_NONE) andalso is_on(ca)
    val c_sav = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, ks, On)
    val off1 = is_cmd(c_sav, CMD_SAVE) andalso is_off(ca)
    val _ = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, kx, On)
    val c_can = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, kg, On)
in
    check(is_cmd(c_def, CMD_UNDO)
        andalso on1
        andalso off1
        andalso is_cmd(c_can, CMD_NONE)
        andalso is_off(ca))
end

fun keymap_file_roundtrip(pf: !Ingress | ): Nat = let
    var kp = buf_make(TEST_BUFFER_BYTES)
    val () = config_keybindings_path(pf | kp)
    var json = buf_make(256)
    val () = buffer_append_string(
        json,
        "[{\"key\":\"C-x C-s\",\"command\":\"save\"},{\"key\":\"Ctrl+Z\",\"command\":\"unbind\"}]\n"
    )
    val jlen = buf_len(json)
    val wr = fs_write_buf(buffer_c_string(kp), json, jlen)
    var km = keymap_empty()
    val () = config_load_keybindings(pf | km)
    var ca = Off: Toggle;
    var cm: KmMods = 0
    var ck: KmKey = 0
    val c_unb = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, TEST_KEY_Z, On)
    val _ = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, TEST_KEY_X, On)
    val c_sav = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, TEST_KEY_S, On)
    val () = buf_free(kp);
    val () = buf_free(json);
    val () = keymap_free(km)
in
    check(ieq(wr, 1) andalso is_cmd(c_unb, CMD_NONE) andalso is_cmd(c_sav, CMD_SAVE))
end

fun check_fmt_entry(km: !Keymap, fmt: &Buf >> _): void =
    if igt(keymap_count(km), 0) then
        keymap_format_entry(km, 0, fmt)
    else
        ()

fun wheel_seq_ok(o: Option_vt(KmSeq)): bool =
    case+ o of
    | ~Some_vt(seq) =>
        ieq(seq.m1, KEYMOD_CTRL) andalso ieq(seq.k1, KEYCODE_WHEEL_UP) andalso ieq(seq.k2, 0)
    | ~None_vt() => false

fun check_wheel_zoom_keymap(km: !Keymap): Nat = let
    var ca = Off: Toggle;
    var cm: KmMods = 0
    var ck: KmKey = 0
    val c_up = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, KEYCODE_WHEEL_UP, On)
    val c_dn = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, KEYCODE_WHEEL_DOWN, On)
    var wseq = buf_make(32);
    val () = buffer_append_string(wseq, "Ctrl+WheelUp")
    val wlen = buf_len(wseq)
    val okp = wheel_seq_ok(keymap_parse_sequence(wseq, 0, wlen))
    val () = buf_free(wseq)
in
    check(is_cmd(c_up, CMD_DOC_FONT_INCREASE)
        andalso is_cmd(c_dn, CMD_DOC_FONT_DECREASE)
        andalso okp)
end

(* A text that names no key, or a modifier outside the three, is no sequence. *)
fun bad_seq(s: string): bool = let
    var b = buf_make(32);
    val () = buffer_append_string(b, s)
    val n = buf_len(b)
    val r = (
        case+ keymap_parse_sequence(b, 0, n) of
          ~Some_vt(seq) => false
        | ~None_vt() => true
    ): bool
    val () = buf_free(b)
in
    r
end

fun bind_parsed(km: &Keymap >> Keymap, o: Option_vt(KmSeq), cmd: Cmd): bool =
    case+ o of
    | ~Some_vt(seq) => keymap_bind(km, seq, cmd)
    | ~None_vt() => false

fun keymap_contracts(pf: !Ingress | ): Nat = let
    var km = keymap_empty()
    val () = keymap_load_defaults(km)
    val ew = check_wheel_zoom_keymap(km)
    var seq = buf_make(32);
    val () = buffer_append_string(seq, "C-x C-s")
    val slen = buf_len(seq)
    val parsed = bind_parsed(km, keymap_parse_sequence(seq, 0, slen), CMD_SAVE)
    var fmt = buf_make(64)
    val () = check_fmt_entry(km, fmt)
    val fmt_ok = igt(buf_len(fmt), 0)
    val e1 = check_chord_flow(km)
    val bad = bad_seq("Hyper+Q") andalso bad_seq("") andalso bad_seq("Ctrl+")
    val () = buf_free(seq);
    val () = buf_free(fmt);
    val () = keymap_free(km)
in
    ew + check(parsed andalso fmt_ok andalso bad) + e1 + keymap_file_roundtrip(pf | )
end

fun make_path_buf(s: string): Buf = let
    var b = buf_make(64);
    val () = buffer_append_string(b, s)
in
    b
end

fun history_back_check(hl0: TabHistList, err: &Nat >> _): TabHistList = let
    val p3 = make_path_buf("/v/dir/c.md");
    var out = buf_make(64)
    var osc: DocY = 0LL;
    var oc: Nat = 0
    val @(hl1, ok) = tab_hist_back(hl0, 0, p3, 45LL, 11, out, osc, oc)
    val out_ok = ieq(c_strcmp(buffer_c_string(out), "/v/dir/b.md"), 0)
    val good = ok andalso out_ok andalso osc = 30LL andalso ieq(oc, 9)
    val () = err := (err + (check(good)))
    val () = buf_free(p3);
    val () = buf_free(out)
in
    hl1
end

(* Place i of a walk as the scroll it is kept with. *)
fun place_scroll(i: int): DocY = let
    val s = llint_of_any_int(i)
in
    if s > 0LL then s else 0LL
end

(* Place i in note p is left for place i + 1 in note q, n times. *)
fun history_walk_on{n:nat} .<n>. (
    hl: TabHistList,
    p: !Buf,
    q: !Buf,
    i: Nat,
    n: int(n)
): TabHistList =
    if n = 0 then
        hl
    else let
        val next = i + 1
        val hl1 = tab_hist_push(hl, 0, p, place_scroll(i), i, q, place_scroll(next), next)
    in
        history_walk_on(hl1, p, q, next, n - 1)
    end

(* Steps back while there is an entry, at most n times: the steps taken and the last place. *)
fun history_walk_back{n:nat} .<n>. (
    hl: TabHistList,
    p: !Buf,
    at: Nat,
    steps: int,
    n: int(n)
): @(TabHistList, int, int) =
    if n = 0 then
        @(hl, steps, at)
    else let
        var out = buf_make(64)
        var osc: DocY = 0LL;
        var oc: Nat = 0
        val @(hl1, ok) = tab_hist_back(hl, 0, p, place_scroll(at), at, out, osc, oc)
        val () = buf_free(out)
    in
        if ok then
            history_walk_back(hl1, p, max(0, docpx_offset(osc, 0LL)), steps + 1, n - 1)
        else
            @(hl1, steps, at)
    end

(* 71 places: the oldest seven went, 63 steps back reach place 7 and no further. *)
fun history_limit_check(p: !Buf, q: !Buf): Nat = let
    val hl = tab_hist_add(THNil(), p, 0LL, 0)
    val hl0 = history_walk_on(hl, p, q, 0, 70)
    val newest = not(tab_hist_can_forward(hl0, 0))
    val @(hl1, steps, at) = history_walk_back(hl0, p, 70, 0, 100)
    val ends = not(tab_hist_can_back(hl1, 0)) andalso tab_hist_can_forward(hl1, 0)
    val () = tab_hist_free(hl1)
in
    check(newest andalso ieq(steps, 63) andalso ieq(at, 7) andalso ends)
end

fun empty_history_replace_check(p1: !Buf): Nat = let
    var emp = buf_make(8)
    val hl_e0 = tab_hist_add(THNil(), emp, 0LL, 0)
    val hl_e1 = tab_hist_push(hl_e0, 0, emp, 0LL, 0, p1, 0LL, 0)
    val ok = not(tab_hist_can_back(hl_e1, 0))
    val () = tab_hist_free(hl_e1)
    val () = buf_free(emp)
in
    check(ok)
end

fun int_text_is{v:int}(n: int(v), expected: string): bool = let
    var b = buf_make(32)
    val () = buffer_append_integer(b, n)
    val ok = ieq(c_strcmp(buffer_c_string(b), expected), 0)
    val () = buf_free(b)
in
    ok
end

fun filter_case(first: natLt(256), second: natLt(256), n: int): Nat = let
    var b = buf_make(16)
    val () = buffer_push_byte(b, first)
    val () = buffer_push_byte(b, second)
    val () = buffer_push_byte(b, 98)
    val w = filter_text_of(b, n)
    val () = buf_free(b)
in
    w
end

(* The text-input filter and the buffer helpers keep their hot-path answers and reject visibly. *)
fun text_filter_contracts(): Nat = let
    val ints_ok =
        int_text_is(0, "0")
            andalso int_text_is(1205, "1205")
            andalso int_text_is(~42, "-42")
            andalso int_text_is(2147483647, "2147483647")
            andalso int_text_is(~1, "-1")
            andalso int_text_is(~9, "-9")
            andalso int_text_is(~10, "-10")
            andalso int_text_is(~19, "-19")
            andalso int_text_is(~2147483647, "-2147483647")
            andalso int_text_is(~2147483647 - 1, "-2147483648")
    val kept_ok = ieq(filter_case(97, 9, 3), 3) andalso ieq(filter_case(97, 1, 3), 2)
    val reject_ok =
        ieq(filter_case(97, 27, 3), 0)
            andalso ieq(filter_case(97, 98, 1000), 0)
            andalso ieq(filter_case(97, 98, ~1), 0)
    var p = buf_make(16)
    val () = buffer_append_string(p, "/a/b.md")
    val slash_ok = ieq(last_slash(p), 3)
    val () = buffer_append_string(p, "")
    val () = buf_clear(p)
    val () = buffer_append_string(p, "plain")
    val none_ok = ieq(last_slash(p), 0)
    val () = buf_free(p)
in
    check(ints_ok andalso kept_ok andalso reject_ok andalso slash_ok andalso none_ok)
end

fun chrome_and_readable_contracts(): Nat = let
    val min_ok =
        ieq(chrome_topbar_h(16), UI_TOPBAR_HEIGHT)
            andalso ieq(chrome_hdr_h(16), UI_PANE_HEADER_HEIGHT)
    val big_ok =
        igt(chrome_topbar_h(50), UI_TOPBAR_HEIGHT)
            andalso igt(chrome_hdr_h(50), UI_PANE_HEADER_HEIGHT)
    val r_sm = ieq(readable_col_w(1400, 20), 850) andalso ieq(readable_col_x(0, 1400, 20), 275)
    val r_lg = igt(readable_col_w(1400, 50), 850) andalso ilt(readable_col_x(0, 1400, 50), 100)
in
    text_filter_contracts() + check(min_ok andalso big_ok andalso r_sm andalso r_lg)
end

(* A thumb and the scroll its start is dragged back to. *)
fun thumb_is(thumb: ScrollThumb(UI_PX_MAX), off: int, len: int): Nat =
    check(ieq(thumb.off, off) andalso ieq(thumb.len, len))

(* A scroll bar's thumb: as before on a short document, and by its share of the track on one whose
   height times the track passes 32 bits, or whose height itself does. *)
fun scroll_bar_contracts(): Nat = let
    val short =
        thumb_is(scroll_thumb(600, 2400LL, 600LL, 900LL), 225, 150)
            + thumb_is(scroll_thumb(600, 2400LL, 600LL, ~5LL), 0, 150)
            + thumb_is(scroll_thumb(600, 2400LL, 600LL, 9999LL), 450, 150)
            + thumb_is(scroll_thumb(10, 2400LL, 600LL, 900LL), 0, 18)
            + check(scroll_at_thumb(600, 2400LL, 600LL, 225LL) = 900LL)
            + check(scroll_at_thumb(600, 2400LL, 600LL, ~1LL) = 0LL)
            + check(scroll_at_thumb(600, 2400LL, 600LL, 451LL) = 1800LL)
    val long =
        thumb_is(scroll_thumb(800, 5400000LL, 800LL, 2699600LL), 391, 18)
            + check(scroll_at_thumb(800, 5400000LL, 800LL, 391LL) = 2699600LL)
            + thumb_is(scroll_thumb(818, 8000000800LL, 800LL, 4000000000LL), 400, 18)
            + check(scroll_at_thumb(818, 8000000800LL, 800LL, 400LL) = 4000000000LL)
in
    short + long
end

(* A tab's scroll moves past an int and stays inside the document. *)
fun tab_scroll_contracts(): Nat = let
    val ts = tabs_of(tabs_append(TNil(), doc_open(), buf_make(0), buf_make(0), 2147483000LL))
    val down = tabs_scroll(ts, 0, 1000, 9000000000LL)
    val past = check(tabs_get_scroll(down, 0) = 2147484000LL)
    val stopped = tabs_scroll(down, 0, 1000, 2147484500LL)
    val end_ok = check(tabs_get_scroll(stopped, 0) = 2147484500LL)
    val above = tabs_scroll(tabs_set_scroll(stopped, 0, 40LL), 0, ~41, 9000000000LL)
    val top_ok = check(tabs_get_scroll(above, 0) = 0LL)
    val set = tabs_set_scroll(above, 0, ~3LL)
    val set_ok = check(tabs_get_scroll(set, 0) = 0LL andalso tabs_get_scroll(set, 1) = 0LL)
    val () = pending_work_publish(tabs_free(set))
in
    past + end_ok + top_ok + set_ok
end

(* A list of k tabs grown to TABS_MAX, each new tab in front. *)
fun full_tabs{k:nat | k <= TABS_MAX} .<TABS_MAX-k>. (k: int(k), ts: TabList(k)): TabList(TABS_MAX) =
    if k < TABS_MAX then
        full_tabs(k + 1, TCons(doc_open(), buf_make(0), buf_make(0), 0LL, ts))
    else
        ts

fun tab_path_is(ts: !Tabs, idx: TabIx, want: string): bool = let
    var path = buf_make(0)
    val () = tabs_get_path(ts, idx, path)
    val same = ieq(c_strcmp(buffer_c_string(path), want), 0)
    val () = buf_free(path)
in
    same
end

(* TABS_MAX tabs fill the list: one more (added, or a copy) is not opened and the count stays;
   a tab replaced in place or moved keeps the count, and after a close a tab opens again. *)
fun tab_limit_contracts(): Nat = let
    val full = full_tabs(0, TNil())
    val first = tabs_of(tabs_replace(full, 0, doc_open(), make_path_buf("ilk.md"), buf_make(0)))
    val first_ok = check(ieq(tabs_len(first), 65536) andalso tab_path_is(first, 0, "ilk.md"))
    val added = tabs_of(tabs_add(first, doc_open(), make_path_buf("fazla.md"), buf_make(0)))
    val add_ok =
        check(ieq(tabs_len(added), 65536) andalso not(tab_path_is(added, 65535, "fazla.md")))
    val copied = tabs_of(tabs_clone_tab(added, 0))
    val copy_ok =
        check(ieq(tabs_len(copied), 65536) andalso not(tab_path_is(copied, 65535, "ilk.md")))
    val moved = tabs_move(copied, 0, 65535)
    val move_ok = check(ieq(tabs_len(moved), 65536) andalso tab_path_is(moved, 65535, "ilk.md"))
    var left: PendingWork = pending_work_none()
    val dropped = tabs_drop_saved(moved, 0, On, left)
    val () = pending_work_publish(left)
    val reopened = tabs_of(tabs_add(dropped, doc_open(), make_path_buf("yeni.md"), buf_make(0)))
    val reopen_ok =
        check(ieq(tabs_len(reopened), 65536) andalso tab_path_is(reopened, 65535, "yeni.md"))
    val () = pending_work_publish(tabs_free(reopened))
in
    first_ok + add_ok + copy_ok + move_ok + reopen_ok
end

fun full_hists{k:nat | k <= TABS_MAX} .<TABS_MAX-k>. (
    k: int(k),
    hl: TabHists(k)
): TabHists(TABS_MAX) =
    if k < TABS_MAX then
        full_hists(k + 1, THCons(HECons(make_path_buf("h.md"), 0LL, 0, HENil()), 0, hl))
    else
        hl

(* One history per tab, so at most TABS_MAX: one more (added, or a copy) is not kept and the
   count stays; after a drop one is added again. *)
fun history_full_contracts(): Nat = let
    val p = make_path_buf("fazla.md")
    val added = tab_hist_add(full_hists(0, THNil()), p, 0LL, 0)
    val add_ok = check(ieq(tab_hist_len(added), 65536))
    val copied = tab_hist_clone(added, 0)
    val copy_ok = check(ieq(tab_hist_len(copied), 65536))
    val dropped = tab_hist_drop(copied, 0)
    val drop_ok = check(ieq(tab_hist_len(dropped), 65535))
    val readded = tab_hist_add(dropped, p, 0LL, 0)
    val readd_ok = check(ieq(tab_hist_len(readded), 65536))
    val () = tab_hist_free(readded)
    val () = buf_free(p)
in
    add_ok + copy_ok + drop_ok + readd_ok
end

fun full_keymap{k:nat | k <= KEYMAP_MAX} .<KEYMAP_MAX-k>. (
    k: int(k),
    km: KeymapOf(k)
): KeymapOf(KEYMAP_MAX) =
    if k < KEYMAP_MAX then
        full_keymap(k + 1, KmCons(keymap_seq(KEYMOD_CTRL, CHAR_LOWER_B, 0, 0), CMD_UNDO, km))
    else
        km

(* KEYMAP_MAX entries fill the table: a new sequence is refused and the count stays; a bound
   sequence still takes its new command. *)
fun keymap_full_contracts(): Nat = let
    var km: Keymap = full_keymap(0, KmNil())
    val fresh = keymap_bind(km, keymap_seq(KEYMOD_CTRL, CHAR_LOWER_Z, 0, 0), CMD_REDO)
    val fresh_ok = check(not(fresh) andalso ieq(keymap_count(km), 65536))
    val again = keymap_bind(km, keymap_seq(KEYMOD_CTRL, CHAR_LOWER_B, 0, 0), CMD_REDO)
    val again_ok = check(again andalso ieq(keymap_count(km), 65536))
    val () = keymap_free(km)
in
    fresh_ok + again_ok
end

fun history_contracts(): Nat = let
    var err: Nat = 0
    val p1 = make_path_buf("/v/dir/a.md");
    val p2 = make_path_buf("/v/dir/b.md")
    val p3 = make_path_buf("/v/dir/c.md");
    val p4 = make_path_buf("/v/dir/d.md")
    val old_p = make_path_buf("/v/dir");
    val new_p = make_path_buf("/v/moved")
    val err_e = empty_history_replace_check(p1) + history_limit_check(p1, p2)
    val err_c = chrome_and_readable_contracts()
    val hl0 = tab_hist_add(THNil(), p1, 10LL, 5)
    val hl1 = tab_hist_push(hl0, 0, p1, 20LL, 7, p2, 0LL, 0)
    val hl2 = tab_hist_push(hl1, 0, p2, 30LL, 9, p3, 0LL, 0)
    val hl3 = history_back_check(hl2, err)
    val mid_ok = tab_hist_can_back(hl3, 0) andalso tab_hist_can_forward(hl3, 0)
    val hl4 = tab_hist_push(hl3, 0, p2, 31LL, 8, p4, 0LL, 0)
    val trunc_ok = tab_hist_can_back(hl4, 0) andalso not(tab_hist_can_forward(hl4, 0))
    val hl5 = tab_hist_rename_prefix(hl4, old_p, new_p)
    val hl6 = tab_hist_drop(tab_hist_move(tab_hist_clone(hl5, 0), 0, 1), 0)
    val len_ok = ieq(tab_hist_len(hl6), 1)
    val () = tab_hist_free(hl6)
    val () =
        (buf_free(p1); buf_free(p2); buf_free(p3); buf_free(p4); buf_free(old_p); buf_free(new_p))
in
    (err + ((err_e + err_c) + check(mid_ok andalso trunc_ok andalso len_ok)))
end

(* ---- The three-way merge ---- *)

fun text_of(s: string): Buf = let
    var b: Buf = buf_make(64)
    val () = buffer_append_string(b, s)
in
    b
end

fun choose_all{k:nat} .<k>. (left: int(k), m: !Merge >> _, c: Nat, ours: bool, theirs: bool): void =
    if left = 0 then
        ()
    else let
        val () = merge_choose(m, c, MergeOurs, toggle_of(ours))
        val () = merge_choose(m, c, MergeTheirs, toggle_of(theirs))
    in
        choose_all(left - 1, m, c + 1, ours, theirs)
    end

fun decided(m: !Merge >> _, ours: bool, theirs: bool): void = let
    val n = airlock_int(merge_chunks(m))
in
    if n >= 0 then
        choose_all(n, m, 0, ours, theirs)
    else
        ()
end

fun result_is(m: !Merge >> _, want: !Buf): bool = let
    var got: Buf = buf_make(64)
    val () = merge_result(m, got)
    val n = buf_len(got)
    val ok = ieq(n, buf_len(want)) andalso buf_range_eq(got, 0, want, 0, n)
    val () = buf_free(got)
in
    ok
end

(* The merge of base, ours and theirs with every change of the chosen sides taken. *)
fun merges_to(
    base: string,
    ours: string,
    theirs: string,
    take_o: bool,
    take_t: bool,
    want: string
): bool = let
    var m: Merge = merge_open(text_of(base), text_of(ours), text_of(theirs))
    val () = decided(m, take_o, take_t)
    val resolved = ieq(merge_pending(m), 0)
    val w = text_of(want)
    val ok = resolved andalso result_is(m, w)
    val () = buf_free(w)
    val () = merge_free(m)
in
    ok
end

fun first_change{k:nat} .<k>. (left: int(k), m: !Merge >> _, c: Nat): ChunkKind =
    if left = 0 then
        ChunkSame
    else let
        val chunk = merge_chunk(m, c)
    in
        case+ chunk.kind of
        | ChunkSame() => first_change(left - 1, m, c + 1)
        | ChunkOurs() => ChunkOurs
        | ChunkTheirs() => ChunkTheirs
        | ChunkAgreed() => ChunkAgreed
        | ChunkConflict() => ChunkConflict
    end

fun kind_is(base: string, ours: string, theirs: string, want: int): bool = let
    var m: Merge = merge_open(text_of(base), text_of(ours), text_of(theirs))
    val n = airlock_int(merge_chunks(m))
    val kind = (
        if n >= 0 then
            first_change(n, m, 0)
        else
            ChunkSame
    ): ChunkKind
    val got = (
        case+ kind of
        | ChunkSame() => 0
        | ChunkOurs() => 1
        | ChunkTheirs() => 2
        | ChunkAgreed() => 3
        | ChunkConflict() => 4
    ): int
    val () = merge_free(m)
in
    ieq(got, want)
end

fun merge_cases(): bool = let
    val both = merges_to("a\nb\nc\n", "a\nB\nc\n", "a\nb\nc\nd\n", true, true, "a\nB\nc\nd\n")
    val none = merges_to("a\nb\nc\n", "a\nB\nc\n", "a\nb\nc\nd\n", false, false, "a\nb\nc\n")
    val ours_only = merges_to("a\nb\nc\n", "a\nB\nc\n", "a\nb\nc\nd\n", true, false, "a\nB\nc\n")
    val conflict = merges_to("x\n", "y\n", "z\n", true, true, "y\nz\n")
    val keep_theirs = merges_to("x\n", "y\n", "z\n", false, true, "z\n")
    val empty_base = merges_to("", "bizim\n", "", true, true, "bizim\n")
    val deleted = merges_to("a\nb\nc\n", "a\nc\n", "a\nb\nc\n", true, true, "a\nc\n")
    val unended = merges_to("a\n", "a\nours", "a\ntheirs", true, true, "a\nours\ntheirs")
    val kinds =
        kind_is("a\n", "b\n", "a\n", 1)
            andalso kind_is("a\n", "a\n", "b\n", 2)
            andalso kind_is("a\n", "b\n", "b\n", 3)
            andalso kind_is("a\n", "b\n", "c\n", 4)
            andalso kind_is("a\nb\n", "A\nb\n", "a\nB\n", 4)
            andalso kind_is("a\nm\nb\n", "A\nm\nb\n", "a\nm\nB\n", 1)
    val () = println!(
        "event=merge_cases both=",
        both,
        " none=",
        none,
        " ours=",
        ours_only,
        " conflict=",
        conflict,
        " theirs=",
        keep_theirs,
        " empty=",
        empty_base,
        " deleted=",
        deleted,
        " unended=",
        unended,
        " kinds=",
        kinds
    )
in
    both
        andalso none
        andalso ours_only
        andalso conflict
        andalso keep_theirs
        andalso empty_base
        andalso deleted
        andalso unended
        andalso kinds
end

(* A pseudo random text of up to 40 short lines over a small alphabet (so lines repeat). *)
fun next_random(x: int): int = let
    val y = ((x % 32768) * 25173) + 13849
in
    y % 65536
end

fun random_lines{k:nat} .<k>. (left: int(k), b: &Buf >> _, x: int): int =
    if left = 0 then
        x
    else let
        val y = next_random(x)
        val () = buf_push(b, test_byte(97 + ((y / 7) % 5)))
        val () = buf_push(b, 10)
    in
        random_lines(left - 1, b, y)
    end

fun random_text(seed: int, b: &Buf >> _): int = let
    val y = next_random(seed)
    val n = airlock_int((y / 3) % 40)
in
    if n >= 0 then random_lines(n, b, y) else y
end

(* Taking everything of one side that changed a copy of the base gives that side. *)
fun roundtrip_once(a: !Buf, b: !Buf): bool = let
    var m1: Merge = merge_open(buffer_clone(a), buffer_clone(b), buffer_clone(a))
    val () = decided(m1, true, true)
    val ours_ok = result_is(m1, b)
    val () = decided(m1, false, false)
    val base_ok = result_is(m1, a)
    val () = merge_free(m1)
    var m2: Merge = merge_open(buffer_clone(a), buffer_clone(a), buffer_clone(b))
    val () = decided(m2, true, true)
    val theirs_ok = result_is(m2, b)
    val () = merge_free(m2)
    var m3: Merge = merge_open(buffer_clone(a), buffer_clone(b), buffer_clone(b))
    val () = decided(m3, true, true)
    val agreed_ok = result_is(m3, b)
    val () = merge_free(m3)
in
    ours_ok andalso base_ok andalso theirs_ok andalso agreed_ok
end

fun roundtrips{k:nat} .<k>. (left: int(k), seed: int, bad: int): int =
    if left = 0 then
        bad
    else let
        var a: Buf = buf_make(128)
        var b: Buf = buf_make(128)
        val s1 = random_text(seed, a)
        val s2 = random_text(s1 + left, b)
        val ok = roundtrip_once(a, b)
        val () = buf_free(a)
        val () = buf_free(b)
    in
        roundtrips(left - 1, s2, (if ok then bad else (bad + 1)))
    end

fun merge_contracts(): Nat = let
    val cases = merge_cases()
    val bad = roundtrips(600, 1, 0)
    val () = println!("event=merge_roundtrips runs=600 bad=", bad)
in
    check(cases andalso ieq(bad, 0))
end

fun run(pf: !Ingress | mode: string, root: string): Nat =
    if ieq(c_strcmp(mode, "image"), 0) then
        images(root)
    else if ieq(c_strcmp(mode, "config"), 0) then
        configuration(pf | root)
    else if ieq(c_strcmp(mode, "document"), 0) then
        documents(DOCUMENT_CASES, 0, 0)
    else if ieq(c_strcmp(mode, "keymap"), 0) then
        keymap_contracts(pf | )
    else if ieq(c_strcmp(mode, "history"), 0) then
        history_contracts()
            + tab_scroll_contracts()
            + scroll_bar_contracts()
            + tab_limit_contracts()
            + history_full_contracts()
            + keymap_full_contracts()
    else if ieq(c_strcmp(mode, "merge"), 0) then
        merge_contracts()
    else
        1

implement main0() =
    if ine(argument_count(), 3) then
        exit(2)
    else let
        val before = mem_live()
        (* The harness opens its own capability (tests may; src/main.dats is the program's only opener). *)
        val (pf | ()) = ingress_open()
        val errors: Nat = run(pf | argument_at(1), argument_at(2))
        prval () = ingress_close(pf)
        val ownership = check(ieq(before, mem_live()))
        val total: Nat = (errors + (ownership))
        val () = println!("event=workspace_contracts mode=", argument_at(1), " errors=", total)
    in
        if igt(total, 0) then exit(1) else ()
    end
