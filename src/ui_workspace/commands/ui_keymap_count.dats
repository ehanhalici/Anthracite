#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/commands/ui_keymap.sats"

(* The table has no static bound on its length (a keybindings file binds as many entries as it
   names), so counting it up is the one arithmetic that stays checked: it is here, apart from
   the strict file of the module (ui_keymap.dats). *)

fun km_count{n,a:nat} .<n>. (km: !KeymapOf(n), acc: int(a)): int(n + a) =
    case+ km of
    | KmNil() => acc
    | KmCons(seq, cmd, rest) => km_count(rest, acc + 1)

implement keymap_count(km) = km_count(km, 0)
