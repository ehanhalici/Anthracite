(* The runner of tests/ingress/verify_tree_fault.py: the application over the vault at argv[2], its
   file tree listed again after each change, with no display. argv[1] names the walk: "fault"
   (directories whose listing fails while the directory argv[3] is there: the script makes it fail) or
   "limit" (more entries than the tree has rows). Each step prints the selected row, ~1 for none;
   the script holds what each must be. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os/process.sats"
#include "support/test_files.hats"
staload "os/selftest_fixture.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "win/input.sats"
staload "foundation/pixel.sats"
staload "data_font/resources/font.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/application/ui.sats"
staload "core_runtime/text_engine_startup.sats"
staload "support/test_os_airlock.sats"

macdef WIN_W = 1100
macdef WIN_H = 720

(* More notes than the tree has rows (MAX_TREE_ITEMS). *)
macdef CROWD = 4001

fun no_mods(): Mods = @{ctrl = false, shift = false, alt = false}

fun step_failed(what: string): void = println!("event=tree_fault status=failed reason=", what)

(* ---- The vault ---- *)

fun note_write(vault: string, name: string): void = let
    val path = need_path_in(vault, name)
    var body = buf_make(8)
    val () = buffer_append_string(body, "not\n")
    val length = buf_len(body)
    val () =
        if ieq(fs_write_buf(buf_cstr(path), body, length), 1) then
            ()
        else
            step_failed("write")
    val () = buf_free(body)
in
    buf_free(path)
end

fun dir_make(vault: string, name: string): void = let
    val path = need_path_in(vault, name)
    val () =
        if ieq(fs_mkdir(buf_cstr(path)), 0) then
            ()
        else
            step_failed("mkdir")
in
    buf_free(path)
end

fun tree_remove(pf: !Ingress | vault: string, name: string): void = let
    val path = need_path_in(vault, name)
in
    case+ answer_done(ingress_answer(pf | NeedOp(FsRemoveTree(path)))) of
    | ~EffectDone() => ()
    | ~EffectFailed(_) => step_failed("remove")
end

fun crowd_write{n:nat} .<n>. (vault: string, left: int(n)): void =
    if left = 0 then
        ()
    else let
        var name = buf_make(16)
        val () = buffer_append_string(name, "a/")
        val () = buffer_append_integer(name, left)
        val () = buffer_append_string(name, ".md")
        val () = note_write(vault, buffer_c_string(name))
        val () = buf_free(name)
    in
        crowd_write(vault, left - 1)
    end

(* ---- The user ---- *)

fun selected(a: !App, step: string): void = let
    val v = app_view(a)
in
    println!("step=", step, " selected=", v.tree_selection)
end

(* The changes in the vault read, and the tree listed again as the context menu's rename does for no
   row; Escape closes the field it opens. *)
fun tree_again(pf: !Ingress | a: !App, f: !Font, step: string): void = let
    val () =
        if app_external_poll(pf | a) then
            ()
        else
            step_failed("no_change_seen")
    val () = app_tree_rename_begin(pf | a, ~1)
    val k = KeyPressOf(key_code(KeyEscape()), None_vt(), no_mods())
    val text = buf_index_open(buf_make(1))
    (* a closed field asks nothing of the shell *)
    val _ = app_key(pf | a, f, k, text)
    val () = bufn_free(text)
    val () = key_press_free(k)
in
    selected(a, step)
end

(* A left press and its release in the middle of the shown row at x. *)
fun row_press(pf: !Ingress | a: !App, f: !Font, row: natLt(8), x: Px): void = let
    val v = app_view(a)
    val h = v.tree_row_height
    val y = v.tree_top + row * h + h / 2
in
    if y < 0 then
        step_failed("row_outside_window")
    else if y <= PX_MAX_VALUE then let
        val b = @{btn = BtnLeft, x = x, y = y, mods = no_mods()}: Pointer
        (* the note a file row opens is not drawn *)
        val _ = app_press(pf | a, f, b, WIN_W, WIN_H)
    in
        app_release(pf | a, b, WIN_W)
    end else
        step_failed("row_outside_window")
end

(* A press on the row's name, and one on the arrow that opens a folder at the depth (the default
   indent is 22 pixels). *)
fun name_press(pf: !Ingress | a: !App, f: !Font, row: natLt(8), step: string): void = let
    val () = row_press(pf | a, f, row, 150)
in
    selected(a, step)
end

fun arrow_press(
    pf: !Ingress | a: !App,
    f: !Font,
    row: natLt(8),
    depth: natLt(3),
    step: string
): void = let
    val () = row_press(pf | a, f, row, 20 + 22 * depth)
in
    selected(a, step)
end

(* ---- The walks ---- *)

(* The listing of the faulty directory fails while the directory switch is there. *)
fun fault_on(switch: string): void =
    if ieq(fs_mkdir(switch), 0) then
        ()
    else
        step_failed("switch_on")

fun fault_off(pf: !Ingress | switch: string): void =
    case+ answer_done(ingress_answer(pf | NeedOp(FsRemoveTree(need_path(switch))))) of
    | ~EffectDone() => ()
    | ~EffectFailed(_) => step_failed("switch_off")

(* The rows of the whole tree: arızalı, arızalı/alt, arızalı/alt/not.md, then the notes of the
   vault; while the listing of arızalı fails, arızalı and the notes. *)
fun fault_walk(pf: !Ingress | a: !App, f: !Font, vault: string, switch: string): void = let
    val () = app_tree_rename_begin(pf | a, ~1)
    val () = note_write(vault, "b.md")
    val () = tree_again(pf | a, f, "start")
    val () = arrow_press(pf | a, f, 0, 0, "open_outer")
    val () = arrow_press(pf | a, f, 1, 1, "open_inner")
    val () = name_press(pf | a, f, 2, "note_in_inner")
    val () = name_press(pf | a, f, 1, "select_inner")
    (* twice: what the first cut listing left out is kept over the second *)
    val () = fault_on(switch)
    val () = note_write(vault, "c.md")
    val () = tree_again(pf | a, f, "cut")
    val () = note_write(vault, "d.md")
    val () = tree_again(pf | a, f, "cut_again")
    val () = fault_off(pf | switch)
    val () = note_write(vault, "e.md")
    val () = tree_again(pf | a, f, "whole")
    val () = name_press(pf | a, f, 2, "inner_still_open")
    (* another row selected during the cut is not given up for the one left out *)
    val () = name_press(pf | a, f, 1, "select_inner_again")
    val () = fault_on(switch)
    val () = note_write(vault, "g.md")
    val () = tree_again(pf | a, f, "cut_third")
    val () = name_press(pf | a, f, 1, "select_note_in_cut")
    val () = fault_off(pf | switch)
    val () = note_write(vault, "h.md")
    val () = tree_again(pf | a, f, "note_stays_selected")
    (* removed while it was left out: a whole listing forgets it, so the one made anew is closed *)
    val () = name_press(pf | a, f, 1, "select_inner_last")
    val () = fault_on(switch)
    val () = tree_remove(pf | vault, "arızalı/alt")
    val () = tree_again(pf | a, f, "cut_and_removed")
    val () = fault_off(pf | switch)
    val () = note_write(vault, "i.md")
    val () = tree_again(pf | a, f, "whole_without_inner")
    val () = dir_make(vault, "arızalı/alt")
    val () = note_write(vault, "arızalı/alt/not.md")
    val () = tree_again(pf | a, f, "inner_made_anew")
in
    name_press(pf | a, f, 2, "inner_is_closed")
end

(* b is the first row; the notes of a, listed before it, then take every row. *)
fun limit_walk(pf: !Ingress | a: !App, f: !Font, vault: string): void = let
    val () = app_tree_rename_begin(pf | a, ~1)
    val () = dir_make(vault, "b")
    val () = note_write(vault, "b/not.md")
    val () = note_write(vault, "c.md")
    val () = tree_again(pf | a, f, "start")
    val () = arrow_press(pf | a, f, 0, 0, "open_b")
    val () = dir_make(vault, "a")
    val () = crowd_write(vault, CROWD)
    val () = tree_again(pf | a, f, "crowded")
    val () = tree_remove(pf | vault, "a")
    val () = tree_again(pf | a, f, "whole")
in
    name_press(pf | a, f, 1, "b_still_open")
end

fun walk(pf: !Ingress | what: string, vault: string, switch: string): void = let
    val a = app_open(pf | vault)
    val f = font_open()
    val () =
        if not(engine_ready(workspace_font_start(pf | f))) then
            step_failed("text_engine")
        else if cstr_same(what, "fault") then
            fault_walk(pf | a, f, vault, switch)
        else if cstr_same(what, "limit") then
            limit_walk(pf | a, f, vault)
        else
            step_failed("usage")
    val () = font_free(f)
in
    app_free(pf | a)
end

implement main0() = let
    val (pf | ()) = ingress_open()
    val before = mem_live()
    val () =
        if ieq(argument_count(), 4) then let
            var root: Buf = buf_make(1)
            val () =
                if selftest_fixture_open(root) then
                    walk(pf | argument_at(1), argument_at(2), argument_at(3))
                else
                    step_failed("fixture")
        in
            buf_free(root)
        end else
            step_failed("usage")
    prval () = ingress_close(pf)
in
    println!("event=tree_fault buf_errors=", test_miss(ieq(before, mem_live())))
end
