#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"
staload "data_font/opentype/substitution/gsub_reverse.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/resources/font_fixture.sats"
staload "font/opentype/substitution/gsub_reverse_contracts.sats"
#include "./../../../support/test_fill.hats"

(* The descriptor bound to the first 16 bytes of an image: the cache holds bound coverages. *)
fun filled(): Nat = let
    val info: OtCoverageInfo = @{
        span = @{offset = 8, length = 6},
        encoding = OtList(),
        count = 1,
        total = 1
    }
in
    case+ ot_coverage_bind(16, info) of
    | ~None_vt() => 1
    | ~Some_vt(bound) => let
            val c = ot_cov_cache_make{16}(2)
            val d = ot_cov_cache_append(c, bound)
            val e = ot_cov_cache_append(d, bound)
            val first = ot_cov_cache_get(e, 0)
            val second = ot_cov_cache_get(e, 1)
            val ok = ieq(first.span.offset, 8) andalso ieq(second.total, 1)
            val () = ot_cov_cache_dispose(e)
        in
            if ok then 0 else 1
        end
end

fun invalid_fields(): Nat = let
    val b = reverse_fixture()
    val fb = bufn_make(4)
    val () = bufn_set32(fb, 0, SIGNED_INT_MAX_VALUE)
    var fields: Buf = buf_index_close(fb)
    val () = test_fill(fields)
    val errors: Nat =
        case+ ot_cov_cache_read(b, ot_fixture_span(b), fields, 20, 10) of
        | ~CoverageCacheRejected(e) => 0
        | ~CoverageCacheAccepted(c) => let
                val () = ot_cov_cache_dispose(c)
            in
                1
            end
    val () = buf_free(fields)
    and () = buf_free(b)
in
    errors
end

fun unfinished(): Nat = let
    val info: OtCoverageInfo = @{
        span = @{offset = 8, length = 6},
        encoding = OtList(),
        count = 1,
        total = 1
    }
in
    case+ ot_coverage_bind(16, info) of
    | ~None_vt() => 1
    | ~Some_vt(bound) => let
            val c = ot_cov_cache_make{16}(2)
            val d = ot_cov_cache_append(c, bound)
            val () = ot_cov_cache_dispose(d)
        in
            0
        end
end

(* The work budget charges a reverse slot 24 bytes per coverage row (OT_COVERAGE_ROW_BYTES in
   ot_reverse_lookup_work.sats), the size of the row descriptor: the unit follows the layout. *)
fun row_unit(): Nat = if sizeof<OtCoverageInfo> = i2sz(24) then 0 else 1

implement reverse_test_cache() = filled() + unfinished() + invalid_fields() + row_unit()
