#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_ast/layout/layout_engine.sats"
#include "data_ast/layout/layout_gate.hats"

(* The wrap columns are (colw - 16) / 9 kept between 25 and 120. The quotient is at most 25 for
   a column narrower than 250 pixels and at least 120 from 1096 pixels on, so only the widths
   between are divided: the width is parsed once against that upper bound. *)
macdef WRAP_COLUMNS_MIN = 25
macdef WRAP_COLUMNS_MAX = 120
macdef WRAP_WIDTH_NARROW = 250
macdef WRAP_WIDTH_WIDE = 1096

implement doc_wrap_cols(colw) = let
    val k = index_below(WRAP_WIDTH_WIDE, colw)
in
    if k >= 0 then (
        if k < WRAP_WIDTH_NARROW then
            WRAP_COLUMNS_MIN
        else
            (k - 16) / 9
    ) else if colw < 0 then
        WRAP_COLUMNS_MIN
    else
        WRAP_COLUMNS_MAX
end
