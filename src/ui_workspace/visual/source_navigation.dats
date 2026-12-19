#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/editing/doc_source_edit.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/visual/source_navigation.sats"

fn edit_of(cmd: Cmd):<1> Option_vt(SourceEdit) =
    if is_cmd(cmd, CMD_CARET_LEFT) then
        Some_vt(SourceLeft())
    else if is_cmd(cmd, CMD_CARET_RIGHT) then
        Some_vt(SourceRight())
    else if is_cmd(cmd, CMD_SELECT_LEFT) then
        Some_vt(SourceSelectLeft())
    else if is_cmd(cmd, CMD_SELECT_RIGHT) then
        Some_vt(SourceSelectRight())
    else if is_cmd(cmd, CMD_BACKSPACE) then
        Some_vt(SourceBackspace())
    else if is_cmd(cmd, CMD_DELETE) then
        Some_vt(SourceDelete())
    else
        None_vt()

fn command(f: !Font, d: &Doc >> Doc, cmd: Cmd, scratch: &Buf >> _):<1> Cmd =
    case+ edit_of(cmd) of
    | ~None_vt() => cmd
    | ~Some_vt(edit) =>
        if doc_source_edit(f, d, edit, scratch) then let
            val () = doc_request_follow(d)
        in
            CMD_NONE()
        end else
            cmd

(* In place: runs cmd on tab k, counted down along the list (unchanged past the end). *)
fun walk{n,k:nat} .<n>. (
    f: !Font,
    ts: &TabList(n) >> TabList(n),
    k: int(k),
    cmd: Cmd,
    scratch: &Buf >> _
):<1> Cmd =
    case+ ts of
    | TNil() => cmd
    | @TCons(d, path, title, scroll, rest) =>
        if k = 0 then let
            val result = command(f, d, cmd, scratch)
            prval () = fold@(ts)
        in
            result
        end else let
            val result = walk(f, rest, k - 1, cmd, scratch)
            prval () = fold@(ts)
        in
            result
        end

(* A negative idx names no tab: the command passes through, as past the end. *)
implement tabs_source_edit(f, ts, idx, cmd, scratch) = let
    val k = tab_ix(idx)
in
    if k >= 0 then let
        var cells = ts
        val result = walk(f, cells, k, cmd, scratch)
    in
        (cells, result)
    end else
        (ts, cmd)
end
