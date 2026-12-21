#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/parser/inline/inl_parse.sats"

(* Private implementation groups share this owner and its linear representation. *)
#include "foundation/ascii_scan.hats"
#include "data_ast/parser/ascii_scan.hats"
#include "data_ast/parser/node_build.hats"
#include "data_ast/parser/inline/private/inl_parse/is_space_tab.hats"
#include "data_ast/parser/inline/private/inl_parse/try_wiki.hats"
#include "data_ast/parser/inline/private/inl_parse/try_html.hats"
#include "data_ast/parser/inline/private/inl_parse/try_math.hats"
