#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "data_ast/document/doc.sats"
staload "data_ast/document/line_limit.sats"

implement{} line_count_fits(n) = n <= DOC_LINE_LIMIT
