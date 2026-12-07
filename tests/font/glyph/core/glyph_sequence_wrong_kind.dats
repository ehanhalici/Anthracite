#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup.sats"

fun illegal{nb,lm:nat | lm <= nb}(b: !BufN(nb), t: !OtSequenceLookupOf(2, lm)): void = let
    val result = ot_alternate_lookup_query_bound(b, t, 10, 1)
in
    ()
end
