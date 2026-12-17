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
   number is parsed once (tab_ix) and every walk counts it down; a length counted up is in
   ui_tab_count.dats, where the list has no static bound. *)
#include "foundation/arith_strict.hats"
#include "foundation/doc_pixel_ops.hats"

(* The parse of a tab number or byte offset a caller holds: the one place a plain int becomes
   a proven one; a negative int names nothing (~1). *)
implement tab_ix(x) = let
    val k = airlock_int(x)
in
    if k >= 0 then k else ~1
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
