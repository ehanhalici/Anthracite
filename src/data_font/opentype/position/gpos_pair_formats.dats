#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"

fun second{n,o,l,x:nat | o + l <= n; o + l <= SZ_MAX; 8 <= l; x <= 16}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    first: OtValueFormatOf(x)
):<1> GposPairFormatRead =
    case+ ot_value_format_word(ot_u16_at(b, s, 6)) of
    | ~ValueFormatRejected() => PairFormatRejected(ot_error(OtFormat(), s))
    | ~ValueFormatAccepted(next) => PairFormatAccepted(@{
            first = first,
            second = next,
            stride = first.size + next.size,
            progress =
                if next.size = 0 then
                    PairContinueSecond()
                else
                    PairContinueFollowing()
        })

implement gpos_pair_formats{n,o,l}(b, s) = let
    val cap = bufn_capacity(b)
in
    case+ ot_value_format_word(ot_u16_at(b, s, 4)) of
    | ~ValueFormatRejected() => PairFormatRejected(ot_error(OtFormat(), s))
    | ~ValueFormatAccepted(first) => second(b, s, first)
end
