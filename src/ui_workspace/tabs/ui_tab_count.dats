#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/tabs/ui_tab_history.sats"

(* The history list has no static bound on its length (linked cells), so counting it up is
   the one arithmetic that stays checked: it is here, apart from the strict files of the module
   (ui_tab.dats, ui_tab_history.dats). *)

fun th_len_m{n,a:nat} .<n>. (hl: !TabHists(n), acc: int(a)): int(n + a) =
    case+ hl of
    | THNil() => acc
    | THCons(_, _, rest) => th_len_m(rest, acc + 1)

implement tab_hist_len(hl) = th_len_m(hl, 0)
