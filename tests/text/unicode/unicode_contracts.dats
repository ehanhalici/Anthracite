#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/bidi/bidi_mirror.sats"
staload "data_text/bidi/bidi_bracket_data.sats"

fun fixture_bytes(value: string): Buf = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val size = (
        case+ strlen_of(value) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    var bytes = buf_make(size + 1)
    val () = buf_append(bytes, c_str_ptr(value), size)
in
    bytes
end

fun bad_brackets(value: string): Nat = let
    val source = fixture_bytes(value)
    val result = bidi_brackets_parse(source)
    val () = buf_free(source)
in
    case+ result of
    | ~BracketsRejected(error) => 0
    | ~BracketsLoaded(data) => let
            val () = bidi_brackets_dispose(data)
        in
            1
        end
end

fun bad_mirrors(value: string): Nat = let
    val source = fixture_bytes(value)
    val result = bidi_mirrors_parse(source)
    val () = buf_free(source)
in
    case+ result of
    | ~MirrorsRejected(error) => 0
    | ~MirrorsLoaded(data) => let
            val () = bidi_mirrors_dispose(data)
        in
            1
        end
end

fun source_errors(): Nat =
    bad_brackets("; 0029; o\n0029; 0000; c\n")
        + bad_brackets("0028; ; o\n0029; 0028; c\n")
        + bad_brackets("0028; 0029; o\n0029; 0028; o\n")
        + bad_mirrors("0028; # missing mapping\n")
        + bad_mirrors("0028; 0029\n0028; 0029\n")
        + bad_mirrors("D800; 0029\n")

fun map_fixture(): BufN(28) = let
    val b = bufn_make(28)
    val () = bufn_set_len(b, 28)
    val () = bufn_set32(b, 0, PROPERTY_MAGIC)
    val () = bufn_set32(b, 1, PROPERTY_VERSION)
    val () = bufn_set32(b, 2, 1)
    val () = bufn_set32(b, 3, 1)
    val () = bufn_set32(b, 4, 0)
    val () = bufn_set32(b, 5, UNICODE_MAX_SCALAR)
    val () = bufn_set32(b, 6, 0)
in
    b
end

fun rejected{kind:int}(bytes: Buf, domain: PropertyDomain(kind)): Nat =
    case+ property_parse(bytes, domain) of
    | ~PropertyRejected(error) => 0
    | ~PropertyLoaded(map) => let
            val () = property_dispose(map)
        in
            1
        end

fun truncations{n:nat} .<n>. (n: int(n), size: int, found: Nat): Nat =
    if n = 0 then
        found
    else let
        val bytes = buf_index_close(map_fixture())
        val sized = buf_set_len_checked(bytes, airlock_int(size))
        val errors = (
            if sized then
                rejected(bytes, WordProperty())
            else let
                val () = buf_free(bytes)
            in
                1
            end
        ): Nat
    in
        truncations(n - 1, (size + 1), found + errors)
    end

fun check_domain(): Nat = rejected(buf_index_close(map_fixture()), BidiProperty())

fun check_value(): Nat = let
    val bytes = map_fixture()
    val () = bufn_set32(bytes, 6, 19)
in
    rejected(buf_index_close(bytes), WordProperty())
end

fun check_range(): Nat = let
    val bytes = map_fixture()
    val () = bufn_set32(bytes, 4, 1)
in
    rejected(buf_index_close(bytes), WordProperty())
end

fun check_version(): Nat = let
    val bytes = map_fixture()
    val () = bufn_set32(bytes, 1, 170000)
in
    rejected(buf_index_close(bytes), WordProperty())
end

fun mirror_rows{n,i:nat | i <= n} .<n-i>. (
    data: !BidiMirrorsOf(n),
    n: int(n),
    i: int(i),
    errors: Nat
): Nat =
    if i >= n then
        errors
    else let
        val+ BidiMirrors(rows, room, count) = data
        val row = arrayptr_get_at<MirrorRow>(rows, i2sz(i))
        val valid =
            ieq(bidi_mirror_codepoint(data, row.cp, 1), row.mirror)
                andalso ieq(bidi_mirror_codepoint(data, row.cp, 2), row.cp)
                andalso ieq(bidi_mirror_codepoint(data, row.cp, 125), row.mirror)
    in
        mirror_rows(data, n, i + 1, errors + test_miss(valid))
    end

fun mirror_unchanged{n:nat}(data: !BidiMirrorsOf(n)): bool =
    ieq(bidi_mirror_codepoint(data, 65, 1), 65)
        andalso ieq(bidi_mirror_codepoint(data, 64830, 1), 64830)
        andalso ieq(bidi_mirror_codepoint(data, 64831, 1), 64831)

fun check_mirror(): Nat =
    case+ bidi_mirrors_load(text_file_read(argument_at(1))) of
    | ~MirrorsRejected(error) => let
            val () = println!("event=mirror_load_failed")
        in
            1
        end
    | ~MirrorsLoaded(data) => let
            val count = bidi_mirror_count(data)
            val errors = mirror_rows(data, count, 0, 0)
            val unchanged = mirror_unchanged(data)
            val () = bidi_mirrors_dispose(data)
            val () = println!(
                "event=mirror_contract count=",
                count,
                " errors=",
                errors,
                " unchanged=",
                unchanged
            )
        in
            (errors + test_miss(unchanged))
        end

fun run(): Nat = let
    val before = mem_live()
    val truncated = truncations(28, 0, 0)
    val domain = check_domain()
    val value = check_value()
    val range = check_range()
    val version = check_version()
    val mirror = check_mirror()
    val source = source_errors()
    val errors: Nat = truncated + domain + value + range + version + mirror + source
    val () = println!(
        "event=unicode_contract_details truncated=",
        truncated,
        " domain=",
        domain,
        " value=",
        value,
        " range=",
        range,
        " version=",
        version,
        " mirror=",
        mirror
    )
    val () = println!("event=unicode_contracts errors=", errors)
in
    (errors + (test_miss(ieq(before, mem_live()))))
end

implement main0() =
    if ine(argument_count(), 2) then
        exit(2)
    else if igt(run(), 0) then
        exit(1)
    else
        ()
