#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/context/ot_context_work.sats"
#include "foundation/arith_strict.hats"

(* The table holds its set offsets (its type), so the offset word of a set is a proven read. *)
implement ot_context_set{n}{o,l,h,c,i}(b, sets, index) =
    ot_child_at{n,o,l}(
        sets.span,
        ot_u16_at(b, sets.span, sets.header + 2 * index),
        sets.header + 2 * sets.count
    )

(* The set holds its count words (its caller compared them with the span once), so the offset word of
   a rule is a proven read. *)
implement ot_context_rule{n,o,l,c,i}(b, set, count, index) =
    ot_child_at{n,o,l}(set, ot_u16_at(b, set, 2 + 2 * index), 2 + 2 * count)
