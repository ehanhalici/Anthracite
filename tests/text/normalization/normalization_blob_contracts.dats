#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "os/files.sats"
staload "os/cstr.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_text/source/text_source.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_validation.sats"
staload "text/normalization/normalization_contracts.sats"
staload "data_text/normalization/normalization_row.sats"
staload "data_text/normalization/normalization_load.sats"
staload "data_text/normalization/normalization_data.sats"

datatype Corruption =
      VersionCorruption
    | SizeCorruption
    | KindCorruption
    | FlagCorruption
    | RangeCorruption
    | ScalarCorruption
    | CycleCorruption
    | ExpansionCorruption

fun corrupt_row{n:nat}(bytes: !BufN(n), base: int, value: int): void = let
    val [i:int] at = airlock_int(base)
in
    if at >= 0 then (
        if 4 * at + 4 <= bufn_capacity(bytes) then
            bufn_set32(bytes, at, airlock_int(value))
        else
            ()
    ) else
        ()
end

fun corrupt_fixed{n:nat | n >= 68}(bytes: !BufN(n), kind: Corruption): void =
    case+ kind of
    | VersionCorruption() => bufn_set32(bytes, 1, 170000)
    | SizeCorruption() => bufn_set32(bytes, 2, SIGNED_INT_MAX_VALUE)
    | KindCorruption() => bufn_set32(bytes, 10, 3)
    | FlagCorruption() => bufn_set32(bytes, 16, 2)
    | RangeCorruption() => bufn_set32(bytes, 11, 1)
    | ExpansionCorruption() => bufn_set32(bytes, 15, 2)
    | ScalarCorruption() => let
            val base =
                (NORMALIZATION_HEADER_WORDS + (bufn_get32(bytes, 2) * NORMALIZATION_ROW_WORDS))
        in
            corrupt_row(bytes, base, UNICODE_SURROGATE_START)
        end
    | CycleCorruption() => let
            val base =
                (NORMALIZATION_HEADER_WORDS + (bufn_get32(bytes, 2) * NORMALIZATION_ROW_WORDS))
        in
            corrupt_row(bytes, base, bufn_get32(bytes, NORMALIZATION_HEADER_WORDS))
        end

fun corrupt(bytes: Buf, kind: Corruption): @(bool, Buf) = let
    val [n:int] indexed = buf_index_open(bytes)
    val ok = bufn_capacity(indexed) >= 68
    val () =
        if bufn_capacity(indexed) >= 68 then
            corrupt_fixed(indexed, kind)
        else
            ()
in
    @(ok, buf_index_close(indexed))
end

fun rejected(bytes: Buf): Nat =
    case+ normalization_parse(bytes) of
    | ~NormalizationRejected(error) => 0
    | ~NormalizationLoaded(data) => let
            val () = normalization_dispose(data)
        in
            1
        end

fun check_corruption(path: string, kind: Corruption): Nat =
    case+ text_file_read(path) of
    | ~TextFileError(code) => 1
    | ~TextFile(raw) => let
            val @(ok, bytes) = corrupt(raw, kind)
        in
            if ok then
                rejected(bytes)
            else let
                val () = buf_free(bytes)
            in
                1
            end
        end

(* Every shorter length of the table is refused by the header. *)
fun truncated{c,n:nat | n <= c; n <= SZ_MAX} .<n>. (n: int(n), bytes: !BufN(c), errors: Nat): Nat =
    if n = 0 then
        errors
    else let
        val accepted = (
            case+ normalization_header_read(bytes, n - 1) of
            | ~NormalizationHeaderInvalid() => false
            | ~NormalizationHeaderValid(_, _, _, _, _) => true
        ): bool
    in
        truncated(n - 1, bytes, errors + test_miss(not(accepted)))
    end

fun all_truncations(path: string): Nat =
    case+ text_file_read(path) of
    | ~TextFileError(code) => 1
    | ~TextFile(owned) => let
            val indexed = buf_index_open(owned)
            val errors = truncated(bufn_len(indexed), indexed, 0)
            val () = bufn_free(indexed)
        in
            errors
        end

fun write_hangul{c:nat}(b: !BufN(c), row: NormalizationRow): void =
    if bufn_capacity(b) >= 68 then
        normalization_row_write(b, 8, row)
    else
        ()

fun hangul_override(): Nat = let
    val bytes = bufn_make(68)
    val () = bufn_set_len(bytes, 68)
    val () = bufn_set32(bytes, 0, NORMALIZATION_MAGIC)
    val () = bufn_set32(bytes, 1, NORMALIZATION_VERSION)
    val () = bufn_set32(bytes, 2, 1)
    val () = bufn_set32(bytes, 5, 3)
    val () = bufn_set32(bytes, 6, 1)
    val row = @{
        cp = 44032,
        ccc = 230,
        kind = NoMapping(),
        offset = 0,
        count = 0,
        depth = 0,
        canonical = 1,
        compatibility = 1,
        excluded = false
    }
    val () = write_hangul(bytes, row)
in
    rejected(buf_index_close(bytes))
end

implement normalization_blob_contracts(path) =
    all_truncations(path)
        + check_corruption(path, VersionCorruption())
        + check_corruption(path, SizeCorruption())
        + check_corruption(path, KindCorruption())
        + check_corruption(path, FlagCorruption())
        + check_corruption(path, RangeCorruption())
        + check_corruption(path, ScalarCorruption())
        + check_corruption(path, CycleCorruption())
        + check_corruption(path, ExpansionCorruption())
        + hangul_override()
