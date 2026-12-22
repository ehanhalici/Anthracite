#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/layout_engine.sats"

(* The wrap columns are (colw - 16) / 9 kept between 25 and 120. The quotient is at most 25 for
   a column narrower than 250 pixels and at least 120 from 1096 pixels on, so only the widths
   between are divided. *)
macdef WRAP_COLUMNS_MIN = 25
macdef WRAP_COLUMNS_MAX = 120
macdef WRAP_WIDTH_NARROW = 250
macdef WRAP_WIDTH_WIDE = 1096

implement doc_wrap_cols(colw) =
    if colw < WRAP_WIDTH_NARROW then
        WRAP_COLUMNS_MIN
    else if colw < WRAP_WIDTH_WIDE then
        (colw - 16) / 9
    else
        WRAP_COLUMNS_MAX
