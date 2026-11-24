#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "os/fs_buf.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "config/conf.sats"
staload "core_runtime/config_io.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/syntax/ast_dump.sats"
staload "data_ast/syntax/ast_verify.sats"
staload "data_ast/parser/block/blk_parse.sats"
staload "data_image/image.sats"
staload "data_image/img_png.sats"
staload "data_image/img_bmp.sats"
staload "data_image/img_jpg.sats"
staload "ui_workspace/common/ui_common.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/tabs/ui_tab_history.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/commands/ui_keymap.sats"
staload "ui_workspace/commands/ui_menu.sats"
staload "ui_workspace/tree/ui_tree.sats"
staload "ui_workspace/application/tree_effects.sats"

macdef TEST_BUFFER_BYTES = 1024
macdef SESSION_FONT_PIXELS = 18
macdef SESSION_DOC_FONT_PIXELS = 72
macdef SESSION_SIDEBAR_PIXELS = 260
macdef DOCUMENT_CASES = 9

datatype Codec = Png | Bmp | Jpeg

fun check(ok: bool): Nat = test_miss(ok)
fun fixture(codec: Codec): Buf = case+ codec of
  | Png() => make_png() | Bmp() => make_bmp() | Jpeg() => make_jpg()
fun decode(codec: Codec,source: !Buf,width: &int >> _,height: &int >> _): Buf = case+ codec of
  | Png() => decode_png(source,width,height)
  | Bmp() => decode_bmp(source,width,height)
  | Jpeg() => decode_jpg(source,width,height)

fun fixture_color{n:nat}(pixels: !BufN(n),red: int,green: int,blue: int,tolerance: int): bool =
  if bufn_capacity(pixels) >= 4 then
    ile(iabs(isub(bufn_get(pixels,0),red)),tolerance)
      andalso ile(iabs(isub(bufn_get(pixels,1),green)),tolerance)
      andalso ile(iabs(isub(bufn_get(pixels,2),blue)),tolerance)
      andalso ieq(bufn_get(pixels,3),255) else false
fun fixture_pixels(codec: Codec,width: int,height: int,red: int,green: int,blue: int,tolerance: int): Nat = let
  val source=fixture(codec)
  var actual_width: int=0
  var actual_height: int=0
  val pixels=decode(codec,source,actual_width,actual_height)
  val dimensions=ieq(actual_width,width) andalso ieq(actual_height,height)
  val indexed=buf_index_open(pixels)
  val color=fixture_color(indexed,red,green,blue,tolerance)
  val ()=buf_free(source)
  val ()=bufn_free(indexed)
in check(dimensions andalso color) end

fun reject_empty(codec: Codec): Nat = let
  val source=buf_make(1)
  var width: int=0
  var height: int=0
  val pixels=decode(codec,source,width,height)
  val rejected=ieq(width,0) andalso ieq(height,0)
  val ()=buf_free(pixels)
  val ()=buf_free(source)
in check(rejected) end

fun test_resize(root: string): Nat = let
  var path: Buf=buf_make(TEST_BUFFER_BYTES)
  val ()=buffer_append_string(path,root)
  val ()=buffer_append_string(path,"/fixture.png")
  val source=make_png()
  val written=fs_write_buf(buffer_c_string(path),source,buf_len(source))
  val ()=buf_free(source)
  val image=img_open()
  val loaded=img_load(image,buffer_c_string(path),text_file_read(buffer_c_string(path)))
  val resized=img_resize(image,2,3)
  val valid=ieq(image_width(image),2) andalso ieq(image_height(image),3)
  val rejected=ieq(img_resize(image,0,3),0) andalso ieq(img_resize(image,2,~1),0)
  val retained=ieq(image_width(image),2) andalso ieq(image_height(image),3)
  val ()=img_free(image)
  val ()=buf_free(path)
in check(ieq(written,1) andalso ieq(loaded,1) andalso ieq(resized,1) andalso valid andalso rejected andalso retained) end

(* Crafted malformed images: a hostile file must be rejected (or decoded
   without stopping the process), never abort the editor. *)
fun put_byte{n:nat}(b: !BufN(n), at: int, v: int): void = let
  val k = airlock_int(at)
in
  if k >= 0 then (if k < bufn_capacity(b) then bufn_set(b, k, v) else ()) else ()
end

fun put4(b: &Buf >> _, at: int, b0: int, b1: int, b2: int, b3: int): void = let
  val () = buf_index_var(b)
  val () = put_byte(b, at, b0)
  val () = put_byte(b, at+1, b1)
  val () = put_byte(b, at+2, b2)
  val () = put_byte(b, at+3, b3)
in
  buf_unindex_var(b)
end

fun crafted_dims(codec: Codec, source: !Buf, expect_w: int, expect_h: int): Nat = let
  var width: int=7
  var height: int=7
  val pixels=decode(codec,source,width,height)
  val ok=ieq(width,expect_w) andalso ieq(height,expect_h)
  val ()=buf_free(pixels)
in check(ok) end

fun crafted_rejected(codec: Codec, source: !Buf): Nat = crafted_dims(codec, source, 0, 0)

fun png_patched_rejected(at: int, b0: int, b1: int, b2: int, b3: int): Nat = let
  var source: Buf=make_png()
  val ()=put4(source,at,b0,b1,b2,b3)
  val r=crafted_rejected(Png(),source)
  val ()=buf_free(source)
in r end

fun png_truncated_rejected(len: int): Nat = let
  val source=make_png()
  val sized=buf_set_len_checked(source,len)
  val r=if sized then crafted_rejected(Png(),source) else 1
  val ()=buf_free(source)
in r end

fun png_malformed(): Nat = let
  val huge_chunk=png_patched_rejected(8,255,255,255,255)
  val huge_dims=png_patched_rejected(16,0,1,0,0)+png_patched_rejected(20,0,1,0,0)
  val max_dims=png_patched_rejected(16,255,255,255,255)+png_patched_rejected(20,255,255,255,255)
  val zero_dim=png_patched_rejected(16,0,0,0,0)+png_patched_rejected(20,0,0,0,0)
  val over_dim=png_patched_rejected(16,0,0,32,1)
  val bad_zlib=png_patched_rejected(41,121,156,99,224)
  val bad_block=png_patched_rejected(43,7,0,0,0)
  val truncated=png_truncated_rejected(45)+png_truncated_rejected(10)
in (huge_chunk+huge_dims)+(max_dims+zero_dim)+over_dim+bad_zlib+bad_block+truncated end

fun bmp_patched(at: int, b0: int, b1: int, b2: int, b3: int, expect_w: int, expect_h: int): Nat = let
  var source: Buf=make_bmp()
  val ()=put4(source,at,b0,b1,b2,b3)
  val r=crafted_dims(Bmp(),source,expect_w,expect_h)
  val ()=buf_free(source)
in r end

fun bmp_offset_beyond_file(): Nat = let
  var source: Buf=make_bmp()
  val ()=put4(source,10,255,255,255,127)
  var width: int=7
  var height: int=7
  val pixels=decode(Bmp(),source,width,height)
  val ok=(ieq(width,2) andalso ieq(height,1)) orelse (ieq(width,0) andalso ieq(height,0))
  val ()=buf_free(pixels)
  val ()=buf_free(source)
in check(ok) end

fun bmp_truncated(): Nat = let
  var source: Buf=buf_make(2)
  val ()=buf_push(source,66)
  val ()=buf_push(source,77)
  val r=crafted_rejected(Bmp(),source)
  val ()=buf_free(source)
in r end

fun bmp_malformed(): Nat = let
  val top_down=bmp_patched(22,255,255,255,255,2,1)
  val huge_w=bmp_patched(18,255,255,255,127,0,0)
  val min_h=bmp_patched(22,0,0,0,128,0,0)
  val negative_off=bmp_patched(10,255,255,255,255,0,0)
  val zero_w=bmp_patched(18,0,0,0,0,0,0)
in (top_down+huge_w+min_h)+(negative_off+zero_w)+bmp_offset_beyond_file()+bmp_truncated() end

fun images(root: string): Nat = let
  val png=fixture_pixels(Png(),1,1,10,20,30,0)
  val bmp=fixture_pixels(Bmp(),2,1,10,20,30,0)
  val jpeg=fixture_pixels(Jpeg(),8,8,40,90,140,30)
  val malformed=reject_empty(Png())+reject_empty(Bmp())+reject_empty(Jpeg())
in (png+bmp)+jpeg+malformed+(png_malformed()+bmp_malformed())+test_resize(root) end

fun session_tab(name: string, rest: Tabs): Tabs = let
  var path: Buf = buf_make(TEST_BUFFER_BYTES)
  val () = buffer_append_string(path, name)
in tabs_append(rest, doc_open(), path, buf_make(0), 0) end

(* Two tabs (the second in the right pane), so the saved indices are checked against them. *)
fun save_session(pf: !Ingress | vault: string): void = let
  val ()=config_set_active_vault(pf | vault)
  var panes: Buf=buf_make(4)
  val ()=buf_push(panes,0) val ()=buf_push(panes,1)
  var directories: Buf=buf_make(TEST_BUFFER_BYTES)
  val tabs: Tabs=session_tab("b.md",session_tab("a.md",TNil()))
  val ()=buffer_append_string(directories,"folder\n")
  val ()=config_save_session(pf | vault,"fixture.ttf",SESSION_FONT_PIXELS,SESSION_DOC_FONT_PIXELS,0,1,0,1,1,
    SESSION_SIDEBAR_PIXELS,panes,directories,tabs)
  val ()=tabs_free(tabs)
  val ()=buf_free(panes)
in buf_free(directories) end

fun tab_count{n:nat} .<n>. (ts: !SessionTabs(n), acc: int): int =
  case+ ts of STabsNil() => acc | STabsCons(p,sc,pn,rest) => tab_count(rest,iadd(acc,1))

fun session_ok(s: !Session): bool =
  case+ s of
  | SessionOf(font,pixels,doc_pixels,view,split,sidebar,width,active,right,tabs,directories) => let
      val active_ok=(case+ active of Some_vt(i) => ieq(i,0) | None_vt() => false): bool
      val right_ok=(case+ right of Some_vt(i) => ieq(i,1) | None_vt() => false): bool
      val tabs_ok=ieq(tab_count(tabs,0),2)
    in ieq(pixels,SESSION_FONT_PIXELS) andalso ieq(doc_pixels,SESSION_DOC_FONT_PIXELS) andalso is_view_edit(view) andalso split
      andalso active_ok andalso right_ok andalso sidebar andalso ieq(width,SESSION_SIDEBAR_PIXELS) andalso tabs_ok
      andalso ieq(c_strcmp(buffer_c_string(font),"fixture.ttf"),0)
      andalso ieq(c_strcmp(buffer_c_string(directories),"folder\n"),0) end

fun load_session(pf: !Ingress | vault: string): Nat = let
  val s=config_load_session(pf | vault)
  val ok=session_ok(s)
  val ()=session_free(s)
in check(ok) end

fun check_md_strip_one(input: string, expected: string): Nat = let
  var src=buf_make(64); var out=buf_make(64)
  val ()=buffer_append_string(src,input)
  val ()=base_name_no_md(src,out)
  val ok=ieq(c_strcmp(buffer_c_string(out),expected),0)
  val ()=buf_free(src); val ()=buf_free(out)
in check(ok) end

fun same_action(a: ContextAction, b: ContextAction): bool = let
  val same = ieq(context_action_code(a), context_action_code(b))
  val () = context_action_free(a) val () = context_action_free(b)
in same end
fun is_ctx_copy(a: ContextAction): bool = same_action(a, CtxClip(ClipCopy()))
fun is_ctx_sel_all(a: ContextAction): bool = same_action(a, CtxClip(ClipSelectAll()))
fun is_ctx_new_note(a: ContextAction): bool = same_action(a, CtxTree(TreeActNewNote()))
fun is_ctx_new_dir(a: ContextAction): bool = same_action(a, CtxTree(TreeActNewDir()))
fun is_ctx_hl(a: ContextAction): bool = same_action(a, CtxWrap(WrapHighlight()))

fun hit_all_root_m {n,j:nat} .<n>. (
  rem: int(n), mv: MenuVariant, i: int(j)
): bool =
  if rem = 0 then true
  else let
    val ry = iadd(20, menu_var_row_y(mv, i))
    val mid_y = ry+idiv(UI_MENU_ITEM_HEIGHT, 2)
  in
    if ieq(menu_hit_root(mv, 20, 20, 260, 40, mid_y), i) then
      hit_all_root_m(rem - 1, mv, i + 1)
    else false
  end

fun hit_all_sub_m {n,j:nat} .<n>. (
  rem: int(n), sub: SubmenuL1, i: int(j)
): bool =
  if rem = 0 then true
  else let
    val ry = iadd(30, menu_sub_row_y(sub, i))
    val mid_y = ry+idiv(UI_MENU_ITEM_HEIGHT, 2)
  in
    if ieq(menu_hit_sub(sub, 30, 30, 240, 50, mid_y), i) then
      hit_all_sub_m(rem - 1, sub, i + 1)
    else false
  end

fun menu_contract_checks(): Nat = let
  val counts_ok =
    ieq(menu_var_count(MenuVarEditText), 10) andalso ieq(menu_var_count(MenuVarImage), 3)
    andalso ieq(menu_var_count(MenuVarReadText), 2) andalso ieq(menu_var_count(MenuVarTreeItem), 5)
    andalso ieq(menu_var_count(MenuVarTreeEmpty), 2) andalso ieq(menu_sub_count(SubNone), 0)
    andalso ieq(menu_sub_count(SubFormat), 4) andalso ieq(menu_sub_count(SubParagraph), 9)
    andalso ieq(menu_sub_count(SubInsert), 6)
  val read_ok = is_ctx_copy(menu_var_action(MenuVarReadText, 0)) andalso is_ctx_sel_all(menu_var_action(MenuVarReadText, 1))
  val empty_ok = is_ctx_new_note(menu_var_action(MenuVarTreeEmpty, 0)) andalso is_ctx_new_dir(menu_var_action(MenuVarTreeEmpty, 1))
  val hl_ok = is_ctx_hl(menu_sub_action(SubFormat, 3)) andalso ieq(c_strcmp(menu_sub_label(SubFormat, 3), "Vurgula"), 0)
  val hit_ok =
    hit_all_root_m(menu_var_count(MenuVarEditText), MenuVarEditText, 0)
    andalso hit_all_root_m(menu_var_count(MenuVarTreeItem), MenuVarTreeItem, 0)
    andalso hit_all_sub_m(menu_sub_count(SubParagraph), SubParagraph, 0)
    andalso igt(menu_var_height(MenuVarEditText), imul(10, UI_MENU_ITEM_HEIGHT))
    andalso igt(menu_sub_height(SubParagraph), imul(9, UI_MENU_ITEM_HEIGHT))
in
  check(counts_ok andalso read_ok andalso empty_ok andalso hl_ok andalso hit_ok)
end

fun make_child_path(base: string, tail: string): Buf = let
  var b = buf_make(128)
  val () = buffer_append_string(b, base)
  val () = buffer_append_string(b, "/")
  val () = buffer_append_string(b, tail)
in b end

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
  val child_ok = ieq(fs_exists(buffer_c_string(copied)), 1) andalso ieq(fs_size(buffer_c_string(copied)), 7)
  val () = (buf_free(fdir); buf_free(sub); buf_free(nested); buf_free(copied))
in
  dup_ok andalso child_ok
end

fun check_delete_guards(pf: !Ingress | v: !Buf, vs: string, out_dir: !Buf, out_file: !Buf): bool = let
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
  ref_root andalso dir_kept andalso ref_esc andalso del_d andalso d_gone andalso del_f andalso f_gone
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
  val () = (buf_free(n0); buf_free(p1); buf_free(p2); buf_free(p3); buf_free(p_empty); buf_free(p_ws); buf_free(dA); buf_free(dB))
in
  ok1 andalso e1a andalso e1b andalso ok2 andalso e2a andalso e2b
    andalso ok3 andalso e3a andalso e3b andalso e3c
    andalso emp1 andalso emp2 andalso kept andalso c1
    andalso okd andalso eda andalso edb andalso edc andalso cd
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

(* A prefs file with numbers that do not fit or are not numbers is rejected (logged):
   the font size falls back to its default, the document size follows it, the sidebar
   width keeps the session's value. *)
fun prefs_ok(s: !Session): bool =
  case+ s of
  | SessionOf(font,pixels,doc_pixels,view,split,sidebar,width,active,right,tabs,directories) =>
    ieq(pixels,SESSION_FONT_PIXELS) andalso ieq(doc_pixels,SESSION_FONT_PIXELS) andalso ieq(width,240)
      andalso ieq(c_strcmp(buffer_c_string(font),"x.ttf"),0)

fun prefs_reject_contracts(pf: !Ingress | ): Nat = let
  var base: Buf=buf_make(TEST_BUFFER_BYTES)
  val ok_dir=ingress_config_dir(pf | base)
  val ()=buffer_append_string(base,"/config.json")
  var body=buf_make(TEST_BUFFER_BYTES)
  val ()=buffer_append_string(body,"{\"font_path\": \"x.ttf\", \"font_px\": 99999999999, \"doc_font_px\": abc, \"sidebar_width\": -}")
  val blen=buf_len(body)
  val written=fs_write_buf(buffer_c_string(base),body,blen)
  var s=session_missing()
  val loaded=config_load_prefs(pf | s)
  val fields=prefs_ok(s)
  val good=ok_dir andalso ieq(written,1) andalso loaded andalso fields
  val ()=session_free(s)
  val ()=buf_free(base) val ()=buf_free(body)
in check(good) end

fun configuration(pf: !Ingress | root: string): Nat = let
  val ()=save_session(pf | root)
  var active: Buf=buf_make(TEST_BUFFER_BYTES)
  val loaded=config_active_vault(pf | active)
  val selected=loaded andalso ieq(c_strcmp(buffer_c_string(active),root),0)
  val ()=buf_free(active)
  val strip_err=check_md_strip_one("/a/din/mini vird.md","mini vird")+check_md_strip_one("/a/din/not.MD","not")+check_md_strip_one("/a/din/resim.png","resim.png")+check_md_strip_one("/a/din/.md",".md")
  val ui_err = menu_contract_checks()+tree_dup_delete_contracts(pf | root)
in prefs_reject_contracts(pf | )+check(selected)+load_session(pf | root)+strip_err+ui_err end

fun document_case(index: int): string =
  if ieq(index,0) then "" else if ieq(index,1) then "alpha\nbeta\n"
  else if ieq(index,2) then "# Baslik\nTurkce İı\n"
  else if ieq(index,3) then "- Ana\n  - Alt\n- Son\n"
  else if ieq(index,4) then "```text\n# kod\n```\n"
  else if ieq(index,5) then "[baglanti](hedef) ve **vurgu**\n"
  else if ieq(index,6) then "é 🙂\n" else if ieq(index,7) then "| a | b |\n|---|---|\n| 1 | 2 |\n"
  else "1. bir\n2) iki\n   3. [ ] uc\n10. on\n2024.yil\n"

fun insert_bytes{remaining:nat} .<remaining>. (remaining: int(remaining),document: &Doc >> Doc,text: string,index: int): void =
  if remaining > 0 then let
    val byte=bufn_make(1)
    val ()=bufn_set(byte,0,c_str_byte(text,index))
    val ()=doc_insert(document,bufn_ptr(byte),1)
    val ()=bufn_free(byte)
  in insert_bytes(remaining-1,document,text,iadd(index,1)) end else ()

fun insert_checked(text: string,document: &Doc >> Doc): void = let val n=airlock_int(c_strlen(text)) in
  if n >= 0 then insert_bytes(n,document,text,0)
  else let val () = println!("event=test_fixture status=rejected reason=negative_length") in anth_die_void() end end

fun compare_document(text: string): Nat = let
  var incremental: Doc = doc_open()
  var reference: Doc = doc_open()
  val ()=insert_checked(text,incremental)
  val ()=doc_insert(reference,c_str_ptr(text),c_strlen(text))
  val ()=ast_parse_all(reference)
  var actual: Buf=buf_make(TEST_BUFFER_BYTES)
  var expected: Buf=buf_make(TEST_BUFFER_BYTES)
  val ()=ast_dump(incremental,actual)
  val ()=ast_dump(reference,expected)
  val ok=buffer_equal_from(actual,expected,0) andalso ieq(ast_verify(incremental),0)
    andalso ieq(ast_verify(reference),0)
  val ()=if ok then () else println!("event=document_mismatch source=",text,
    " incremental=",buffer_c_string(actual)," reference=",buffer_c_string(expected))
  val ()=buf_free(actual)
  val ()=buf_free(expected)
  val ()=doc_free(incremental)
  val ()=doc_free(reference)
in check(ok) end

fun undo_crash_regression(): Nat = let
  var doc: Doc = doc_open()
  val text = "first line\nsecond line\nthird line\n"
  val () = doc_insert(doc, c_str_ptr(text), c_strlen(text))
  val () = doc_insert(doc, c_str_ptr("extra\n"), 6)
  val () = doc_undo(doc)
  val () = doc_undo(doc)
  val () = doc_undo(doc)
  val () = doc_redo(doc)
  val () = doc_redo(doc)
  val ok1 = ieq(ast_verify(doc), 0) andalso igt(doc_text_len(doc), 0)
  val () = doc_free(doc)
in check(ok1) end

fun documents{remaining:nat} .<remaining>. (remaining: int(remaining),index: int,acc: Nat): Nat =
  if remaining > 0 then documents(remaining-1,iadd(index,1),acc+compare_document(document_case(index)))
  else acc+undo_crash_regression()

fun check_chord_flow(km: !Keymap): Nat = let
  var ca = Off: Toggle; var cm = 0: int; var ck = 0: int
  val kz = c_str_byte("z", 0); val kx = c_str_byte("x", 0)
  val ks = c_str_byte("s", 0); val kg = c_str_byte("g", 0)
  val c_def = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, kz, On)
  val c_pre = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, kx, On)
  val on1 = is_cmd(c_pre, CMD_NONE) andalso is_on(ca)
  val c_sav = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, ks, On)
  val off1 = is_cmd(c_sav, CMD_SAVE) andalso is_off(ca)
  val _ = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, kx, On)
  val c_can = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, kg, On)
in
  check(is_cmd(c_def, CMD_UNDO) andalso on1 andalso off1 andalso is_cmd(c_can, CMD_NONE) andalso is_off(ca))
end

fun keymap_file_roundtrip(pf: !Ingress | ): Nat = let
  var kp = buf_make(TEST_BUFFER_BYTES)
  val () = config_keybindings_path(pf | kp)
  var json = buf_make(256)
  val () = buffer_append_string(json, "[{\"key\":\"C-x C-s\",\"command\":\"save\"},{\"key\":\"Ctrl+Z\",\"command\":\"unbind\"}]\n")
  val jlen = buf_len(json)
  val wr = fs_write_buf(buffer_c_string(kp), json, jlen)
  var km = keymap_empty()
  val () = config_load_keybindings(pf | km)
  var ca = Off: Toggle; var cm = 0: int; var ck = 0: int
  val c_unb = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, c_str_byte("z", 0), On)
  val _ = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, c_str_byte("x", 0), On)
  val c_sav = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, c_str_byte("s", 0), On)
  val () = buf_free(kp); val () = buf_free(json); val () = keymap_free(km)
in check(ieq(wr, 1) andalso is_cmd(c_unb, CMD_NONE) andalso is_cmd(c_sav, CMD_SAVE)) end

fun check_fmt_entry(km: !Keymap, fmt: &Buf >> _): void =
  if igt(keymap_count(km), 0) then keymap_format_entry(km, 0, fmt) else ()

fun wheel_seq_ok(o: Option_vt(KmSeq)): bool =
  case+ o of
  | ~Some_vt(seq) => ieq(seq.m1, KEYMOD_CTRL) andalso ieq(seq.k1, KEYCODE_WHEEL_UP) andalso ieq(seq.k2, 0)
  | ~None_vt() => false

fun check_wheel_zoom_keymap(km: !Keymap): Nat = let
  var ca = Off: Toggle; var cm = 0: int; var ck = 0: int
  val c_up = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, KEYCODE_WHEEL_UP, On)
  val c_dn = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, KEYCODE_WHEEL_DOWN, On)
  var wseq = buf_make(32); val () = buffer_append_string(wseq, "Ctrl+WheelUp")
  val wlen = buf_len(wseq)
  val okp = wheel_seq_ok(keymap_parse_sequence(wseq, 0, wlen))
  val () = buf_free(wseq)
in
  check(is_cmd(c_up, CMD_DOC_FONT_INCREASE) andalso is_cmd(c_dn, CMD_DOC_FONT_DECREASE) andalso okp)
end

(* A text that names no key, or a modifier outside the three, is no sequence. *)
fun bad_seq(s: string): bool = let
  var b = buf_make(32); val () = buffer_append_string(b, s)
  val n = buf_len(b)
  val r = (case+ keymap_parse_sequence(b, 0, n) of ~Some_vt(seq) => false | ~None_vt() => true): bool
  val () = buf_free(b)
in r end

fun bind_parsed(km: &Keymap >> Keymap, o: Option_vt(KmSeq), cmd: Cmd): bool =
  case+ o of
  | ~Some_vt(seq) => let val () = keymap_bind(km, seq, cmd) in true end
  | ~None_vt() => false

fun keymap_contracts(pf: !Ingress | ): Nat = let
  var km = keymap_empty()
  val () = keymap_load_defaults(km)
  val ew = check_wheel_zoom_keymap(km)
  var seq = buf_make(32); val () = buffer_append_string(seq, "C-x C-s")
  val slen = buf_len(seq)
  val parsed = bind_parsed(km, keymap_parse_sequence(seq, 0, slen), CMD_SAVE)
  var fmt = buf_make(64)
  val () = check_fmt_entry(km, fmt)
  val fmt_ok = igt(buf_len(fmt), 0)
  val e1 = check_chord_flow(km)
  val bad = bad_seq("Hyper+Q") andalso bad_seq("") andalso bad_seq("Ctrl+")
  val () = buf_free(seq); val () = buf_free(fmt); val () = keymap_free(km)
in ew+check(parsed andalso fmt_ok andalso bad)+e1+keymap_file_roundtrip(pf | ) end

fun make_path_buf(s: string): Buf = let
  var b = buf_make(64); val () = buffer_append_string(b, s)
in b end

fun history_back_check(hl0: TabHistList, err: &Nat >> _): TabHistList = let
  val p3 = make_path_buf("/v/dir/c.md"); var out = buf_make(64)
  var osc = 0: int; var oc = 0: int
  val @(hl1, ok) = tab_hist_back(hl0, 0, p3, 45, 11, out, osc, oc)
  val out_ok = ieq(c_strcmp(buffer_c_string(out), "/v/dir/b.md"), 0)
  val good = ok andalso out_ok andalso ieq(osc, 30) andalso ieq(oc, 9)
  val () = err := (err+( check(good)))
  val () = buf_free(p3); val () = buf_free(out)
in hl1 end

fun empty_history_replace_check(p1: !Buf): Nat = let
  var emp = buf_make(8)
  val hl_e0 = tab_hist_add(THNil(), emp, 0, 0)
  val hl_e1 = tab_hist_push(hl_e0, 0, emp, 0, 0, p1, 0, 0)
  val ok = not(tab_hist_can_back(hl_e1, 0))
  val () = tab_hist_free(hl_e1)
  val () = buf_free(emp)
in
  check(ok)
end

fun int_text_is(n: int, expected: string): bool = let
  var b = buf_make(32)
  val () = buffer_append_integer(b, n)
  val ok = ieq(c_strcmp(buffer_c_string(b), expected), 0)
  val () = buf_free(b)
in ok end

fun filter_case(first: int, second: int, n: int): Nat = let
  var b = buf_make(16)
  val () = buffer_push_byte(b, first)
  val () = buffer_push_byte(b, second)
  val () = buffer_push_byte(b, 98)
  val w = ingress_filter_text(b, n)
  val () = buf_free(b)
in w end

(* The text-input filter and the buffer helpers keep their hot-path answers and reject visibly. *)
fun text_filter_contracts(): Nat = let
  val ints_ok = int_text_is(0, "0") andalso int_text_is(1205, "1205") andalso int_text_is(~42, "-42")
    andalso int_text_is(2147483647, "2147483647")
  val kept_ok = ieq(filter_case(97, 9, 3), 3) andalso ieq(filter_case(97, 1, 3), 2)
  val reject_ok = ieq(filter_case(97, 27, 3), 0) andalso ieq(filter_case(97, 98, 1000), 0) andalso ieq(filter_case(97, 98, ~1), 0)
  var p = buf_make(16)
  val () = buffer_append_string(p, "/a/b.md")
  val slash_ok = ieq(last_slash(p), 3)
  val () = buffer_append_string(p, "")
  val () = buf_clear(p)
  val () = buffer_append_string(p, "plain")
  val none_ok = ieq(last_slash(p), 0)
  val () = buf_free(p)
in check(ints_ok andalso kept_ok andalso reject_ok andalso slash_ok andalso none_ok) end

fun chrome_and_readable_contracts(): Nat = let
  val min_ok = ieq(chrome_topbar_h(16), UI_TOPBAR_HEIGHT) andalso ieq(chrome_hdr_h(16), UI_PANE_HEADER_HEIGHT)
  val big_ok = igt(chrome_topbar_h(50), UI_TOPBAR_HEIGHT) andalso igt(chrome_hdr_h(50), UI_PANE_HEADER_HEIGHT)
  val r_sm = ieq(readable_col_w(1400, 20), 850) andalso ieq(readable_col_x(0, 1400, 20), 275)
  val r_lg = igt(readable_col_w(1400, 50), 850) andalso ilt(readable_col_x(0, 1400, 50), 100)
in
  text_filter_contracts()+check(min_ok andalso big_ok andalso r_sm andalso r_lg)
end

fun history_contracts(): Nat = let
  var err: Nat = 0
  val p1 = make_path_buf("/v/dir/a.md"); val p2 = make_path_buf("/v/dir/b.md")
  val p3 = make_path_buf("/v/dir/c.md"); val p4 = make_path_buf("/v/dir/d.md")
  val old_p = make_path_buf("/v/dir"); val new_p = make_path_buf("/v/moved")
  val err_e = empty_history_replace_check(p1)
  val err_c = chrome_and_readable_contracts()
  val hl0 = tab_hist_add(THNil(), p1, 10, 5)
  val hl1 = tab_hist_push(hl0, 0, p1, 20, 7, p2, 0, 0)
  val hl2 = tab_hist_push(hl1, 0, p2, 30, 9, p3, 0, 0)
  val hl3 = history_back_check(hl2, err)
  val mid_ok = tab_hist_can_back(hl3, 0) andalso tab_hist_can_forward(hl3, 0)
  val hl4 = tab_hist_push(hl3, 0, p2, 31, 8, p4, 0, 0)
  val trunc_ok = tab_hist_can_back(hl4, 0) andalso not(tab_hist_can_forward(hl4, 0))
  val hl5 = tab_hist_rename_prefix(hl4, old_p, new_p)
  val hl6 = tab_hist_drop(tab_hist_move(tab_hist_clone(hl5, 0), 0, 1), 0)
  val len_ok = ieq(tab_hist_len(hl6), 1)
  val () = tab_hist_free(hl6)
  val () = (buf_free(p1); buf_free(p2); buf_free(p3); buf_free(p4); buf_free(old_p); buf_free(new_p))
in (err+( (err_e+err_c)+check(mid_ok andalso trunc_ok andalso len_ok))) end

fun run(pf: !Ingress | mode: string,root: string): Nat =
  if ieq(c_strcmp(mode,"image"),0) then images(root)
  else if ieq(c_strcmp(mode,"config"),0) then configuration(pf | root)
  else if ieq(c_strcmp(mode,"document"),0) then documents(DOCUMENT_CASES,0,0)
  else if ieq(c_strcmp(mode,"keymap"),0) then keymap_contracts(pf | )
  else if ieq(c_strcmp(mode,"history"),0) then history_contracts()
  else 1

implement main0() =
  if ine(c_argc(),3) then exit(2) else let
    val before=mem_live()
    (* The harness opens its own capability (tests may; src/main.dats is the program's only opener). *)
    val (pf | ()) = ingress_open()
    val errors: Nat =run(pf | c_argv(1),c_argv(2))
    prval () = ingress_close(pf)
    val ownership=check(ieq(before,mem_live()))
    val total: Nat =(errors+(ownership))
    val ()=println!("event=workspace_contracts mode=",c_argv(1)," errors=",total)
  in if igt(total,0) then exit(1) else () end
