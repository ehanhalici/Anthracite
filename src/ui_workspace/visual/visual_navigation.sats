staload "mem.sats"
staload "data_font/resources/font.sats"
staload "core_render/render.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_cmd.sats"

fun tabs_visual_vertical(
    f: !Font,
    r: !Rend,
    ts: Tabs,
    idx: int,
    cmd: Cmd,
    scratch: &Buf >> _
): @(Tabs, Cmd)
(* Whether tabs_visual_vertical acts on cmd: a caret or selection move up / down. It passes
   every other command through unchanged, and leaves the tabs as they were. *)
fun visual_vertical_cmd(cmd: Cmd): bool
