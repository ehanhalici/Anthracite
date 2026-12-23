#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef DOC_OPEN_HIDDEN_INITIAL_BYTES = 64
(* Notes above 50 MB are not opened. *)
macdef DOC_REGIONS_INITIAL = 64
macdef DOC_TAKE_HIDDEN_BUFFER_INITIAL_BYTES = 0
macdef TAKE_GAP_BUFFER_INITIAL_BYTES = 1
macdef DOC_SAVE_BUFFER_INITIAL_BYTES = 16
macdef REPLACE_TASK_MARK_BUFFER_INITIAL_BYTES = 2

staload "mem.sats"
#include "mem_array.hats"
staload "foundation/instant.sats"
staload "foundation/arith.sats"
staload "airlock.sats"
staload "flag.sats"
staload "effect/need.sats"
staload "os/cstr.sats"
staload "data_text/utf8/utf8_work.sats"
staload "data_text/caret/caret_step.sats"
staload "data_ast/document/doc.sats"
staload "foundation/work_tally.sats"
staload "data_ast/document/doc_work.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
#include "foundation/doc_pixel_ops.hats"
#include "foundation/quotient.hats"
staload "data_ast/document/doc_anchor.sats"
staload "data_ast/document/line_limit.sats"
staload _ = "data_ast/document/line_limit.dats"
staload "data_ast/layout/layout.sats"
staload "data_ast/document/doc_layout_cache.sats"
staload "data_ast/document/doc_layout_input.sats"
staload "data_ast/layout/layout_engine.sats"
staload "data_ast/document/doc_visual.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_ast/document/doc_geometry.sats"
staload "foundation/mem_bytes.sats"
staload _ = "foundation/mem_bytes.dats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/parser/block/blk_parse.sats"
staload "data_ast/folding/fold_region.sats"
staload "data_ast/folding/fold_column.sats"

#define DOC_OP_NONE 0
#define DOC_OP_TYPING 1
#define DOC_OP_BATCH 2

(* The folds of a snapshot. *)
vtypedef KeptFolds = FoldColumn(DOC_TEXT_MAX)

(* HistN(n): a snapshot chain of exactly n entries, so every walk has the
   length as its termination metric (no fuel). Hist hides the length. An entry
   is the text, the caret and the folds. *)
datavtype HistN(int) =
    | HNil(0) of ()
    | {n:nat} HCons(n + 1) of (Buf, DocPos, KeptFolds, HistN(n))

vtypedef Hist = [n:nat] HistN(n)

(* Private implementation groups share this owner and its linear representation. *)
#include "data_ast/document/private/doc/gap_nodes.hats"
#include "data_ast/document/private/doc/line_table.hats"
#include "data_ast/document/private/doc/hist_free.hats"
#include "data_ast/document/private/doc/doc_disk.hats"
#include "data_ast/document/private/doc/fold_has.hats"
#include "data_ast/document/private/doc/folds_apply_edit.hats"
#include "data_ast/document/private/doc/gap_room.hats"
#include "data_ast/document/private/doc/count_edit.hats"
#include "data_ast/document/private/doc/heading_kind.hats"
#include "data_ast/document/private/doc/node_container.hats"
#include "data_ast/document/private/doc/node_append.hats"
#include "data_ast/document/private/doc/find_line_owner_node.hats"
#include "data_ast/document/private/doc/edit_damage.hats"
#include "data_ast/document/private/doc/line_ends.hats"
#include "data_ast/document/private/doc/folds_follow_edit.hats"
#include "data_ast/document/private/doc/line_heading_pad.hats"
#include "data_ast/document/private/doc/doc_insert_reparse.hats"
#include "data_ast/document/private/doc/doc_down_target.hats"
#include "data_ast/document/private/doc/page_down_select.hats"
#include "data_ast/document/private/doc/find_task_node_up.hats"
#include "data_ast/document/private/doc/selftest_fm_check.hats"
#include "data_ast/document/private/doc/span_covered.hats"
#include "data_ast/document/private/doc/doc_geometry_owner.hats"
#include "data_ast/document/private/doc/doc_selftest.hats"
