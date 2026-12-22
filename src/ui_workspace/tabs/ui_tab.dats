#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "foundation/instant.sats"
staload "airlock.sats"
staload "flag.sats"
staload "effect/need.sats"
staload "os/cstr.sats"
staload "os/diag.sats"
staload "data_text/caret/caret_step.sats"
staload "data_ast/document/doc.sats"
staload "ui_workspace/common/ui_common.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_cmd.sats"

#include "common.hats"
#include "foundation/checked_ix.hats"
staload "foundation/arith.sats"

(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict): a tab
   number is parsed by its caller (tab_ix) and every walk counts it down; a length counted up is
   in ui_tab_count.dats, where the list has no static bound. *)
#include "foundation/arith_strict.hats"
#include "foundation/doc_pixel_ops.hats"

(* The parse of a tab number or byte offset a caller holds: the one place a plain int becomes
   a proven one, indexed as the 32-bit int it is (llint_of_any_int); a negative int names
   nothing (~1). *)
implement tab_ix(x) = let
    val k = int_of_llint(llint_of_any_int(x))
in
    if k >= 0 then k else ~1
end

(* The count is at most TABS_MAX (the bound of TCons), so it is counted up in strict
   arithmetic: acc + n stays the count of the whole list. *)
fun tabs_len_walk{n,a:nat | n + a <= TABS_MAX} .<n>. (ts: !TabList(n), acc: int(a)):<1> int(n + a) =
    case+ ts of
    | TNil() => acc
    | TCons(doc, _p, _t, _s, rest) => let
            val () = doc_touch(doc)
        in
            tabs_len_walk(rest, acc + 1)
        end

implement tabs_bounded(ts) =
    case+ ts of
    | TNil() => ()
    | TCons(_, _, _, _, _) => ()

implement tabs_len(ts) = let
    val () = tabs_bounded(ts)
in
    tabs_len_walk(ts, 0)
end

(* The position of the tab whose path is p, or ~1; positions count up to TABS_MAX. *)
fun tabs_find_path_walk{n,c:nat | n + c <= TABS_MAX} .<n>. (
    ts: !TabList(n),
    p: !Buf,
    cur: int(c)
):<1> [r:int | r >= ~1] int(r) =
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

implement tabs_find_path(ts, p) = let
    val () = tabs_bounded(ts)
in
    tabs_find_path_walk(ts, p, 0)
end

(* Initial allocation policy; capacities are measured in bytes. *)
macdef OPEN_LOADED_TITLE_INITIAL_BYTES = 8
macdef REPLACE_LOADED_TITLE_INITIAL_BYTES = 8

(* Private implementation groups share this owner and its linear representation. *)
#include "ui_workspace/tabs/private/ui_tab/tab_walk.hats"
#include "ui_workspace/tabs/private/ui_tab/touch_doc.hats"
#include "ui_workspace/tabs/private/ui_tab/run_cmd.hats"
#include "ui_workspace/tabs/private/ui_tab/replace_loaded.hats"
#include "ui_workspace/tabs/private/ui_tab/tabs_jump.hats"
#include "ui_workspace/tabs/private/ui_tab/closed_docs.hats"
