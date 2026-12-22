staload "mem.sats"
staload "data_font/resources/font.sats"
staload "core_render/render.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_cmd.sats"

(* The commands that take the caret to the row above or below, alone or selecting. *)
datatype VerticalEdit =
      MoveUp
    | MoveDown
    | SelectUp
    | SelectDown

fun visual_vertical_of(cmd: Cmd):<1> Option_vt(VerticalEdit)

fun tabs_visual_vertical(
    f: !Font,
    r: !Rend,
    ts: Tabs,
    idx: TabIx,
    cmd: Cmd,
    scratch: &Buf >> _
):<1> @(Tabs, Cmd)
(* Whether tabs_visual_vertical acts on cmd: a caret or selection move up / down. It passes
   every other command through unchanged, and leaves the tabs as they were. *)
fun visual_vertical_cmd(cmd: Cmd):<1> bool
