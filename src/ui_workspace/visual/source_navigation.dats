#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/editing/doc_source_edit.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/visual/source_navigation.sats"

fun edit_of(cmd: Cmd): Option_vt(SourceEdit) =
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

fun command(f: !Font, d: &Doc >> Doc, cmd: Cmd, scratch: &Buf >> _): Cmd =
    case+ edit_of(cmd) of
    | ~None_vt() => cmd
    | ~Some_vt(edit) =>
        if doc_source_edit(f, d, edit, scratch) then let
            val () = doc_request_follow(d)
        in
            CMD_NONE()
        end else
            cmd

(* In place: runs cmd on tab idx (unchanged past the end). *)
fun walk{n:nat} .<n>. (
    f: !Font,
    ts: &TabList(n) >> TabList(n),
    idx: int,
    cmd: Cmd,
    scratch: &Buf >> _
): Cmd =
    case+ ts of
    | TNil() => cmd
    | @TCons(d, path, title, scroll, rest) =>
        if ieq(idx, 0) then let
            val result = command(f, d, cmd, scratch)
            prval () = fold@(ts)
        in
            result
        end else let
            val result = walk(f, rest, isub(idx, 1), cmd, scratch)
            prval () = fold@(ts)
        in
            result
        end

implement tabs_source_edit(f, ts, idx, cmd, scratch) = let
    var cells = ts
    val result = walk(f, cells, idx, cmd, scratch)
in
    (cells, result)
end
