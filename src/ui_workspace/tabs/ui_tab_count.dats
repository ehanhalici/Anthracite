#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "os/cstr.sats"
staload "data_ast/document/doc.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/tabs/ui_tab_history.sats"

(* The two lists have no static bound on their length (tabs and histories are linked cells), so
   counting them up is the one arithmetic that stays checked: it is here, apart from the strict
   files of the module (ui_tab.dats, ui_tab_history.dats), which count positions down. *)

fun tabs_len_walk{n,a:nat} .<n>. (ts: !TabList(n), acc: int(a)): int(n + a) =
    case+ ts of
    | TNil() => acc
    | TCons(doc, _p, _t, _s, rest) => let
            val () = doc_touch(doc)
        in
            tabs_len_walk(rest, acc + 1)
        end

implement tabs_len(ts) = tabs_len_walk(ts, 0)

fun th_len_m{n,a:nat} .<n>. (hl: !TabHists(n), acc: int(a)): int(n + a) =
    case+ hl of
    | THNil() => acc
    | THCons(_, _, rest) => th_len_m(rest, acc + 1)

implement tab_hist_len(hl) = th_len_m(hl, 0)

fun tabs_find_path_walk{n,c:nat} .<n>. (
    ts: !TabList(n),
    p: !Buf,
    cur: int(c)
): [r:int | r >= ~1] int(r) =
    case+ ts of
    | TNil() => ~1
    | TCons(doc, path, title, sc, rest) => let
            val found = c_strcmp(buffer_c_string(path), buffer_c_string(p)) = 0
        in
            if found then
                cur
            else
                tabs_find_path_walk(rest, p, cur + 1)
        end

implement tabs_find_path(ts, p) = tabs_find_path_walk(ts, p, 0)
