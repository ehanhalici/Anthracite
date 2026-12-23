#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef AST_PARSE_ALL_RES_INITIAL_BYTES = 4
macdef AST_REPARSE_DO_RESYNC_INITIAL_BYTES = 64

(* The deepest block nesting still scanned for more (MAX_BLOCK_DEPTH of ast.sats): a quote or a
   callout one level deeper is plain text. *)
stadef BLOCK_DEPTH_MAX = 12

staload "mem.sats"
#ifdef ANTHRACITE_PHASE_PROBE
#then
staload "core_runtime/performance.sats"
#endif
staload "foundation/work_tally.sats"
staload "data_ast/document/doc_work.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "flag.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/document/doc.sats"
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
staload "data_ast/layout/layout.sats"
staload "data_ast/document/doc_layout_input.sats"
staload "data_ast/parser/block/blk_parse.sats"
staload "data_ast/parser/inline/inl_parse.sats"

(* Private implementation groups share this owner and its linear representation. *)
#include "foundation/ascii_scan.hats"
#include "data_ast/parser/ascii_scan.hats"
#include "data_ast/parser/node_build.hats"
#include "data_ast/parser/block/private/blk_parse/line_end.hats"
#include "data_ast/parser/block/private/blk_parse/parse_fenced_code.hats"
#include "data_ast/parser/block/private/blk_parse/parse_table_row.hats"
#include "data_ast/parser/block/private/blk_parse/bsearch_resync.hats"
#include "data_ast/parser/block/private/blk_parse/find_last_top.hats"
