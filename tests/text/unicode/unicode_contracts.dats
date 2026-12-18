#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/bidi/bidi_mirror.sats"
staload "data_text/bidi/bidi_bracket_data.sats"

fun append_checked(b: &Buf >> Buf, value: string, size: int): void = let
    val n = airlock_int(size)
in
    if n >= 0 then
        buf_append(b, c_str_ptr(value), n)
    else let
        val () = println!("event=test_fixture status=rejected reason=negative_length")
    in
        anth_die_void()
    end
end

fun fixture_bytes(value: string): Buf = let
    val size = c_strlen(value)
    var bytes = buf_make(airlock_int(size + 1))
    val () = append_checked(bytes, value, size)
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

fun mirror_rows{n:nat} .<n>. (n: int(n), data: !BidiMirrors, i: int, errors: Nat): Nat =
    if n = 0 then
        errors
    else let
        val+ BidiMirrors(rows, count) = data
        val r = airlock_int(i)
        val inside = r >= 0 andalso r < count
        val cp = (
            if r < 0 then
                0
            else if r >= count then
                0
            else
                bufn_get32(rows, 2 * r)
        ): int
        val expected = (
            if r < 0 then
                ~1
            else if r >= count then
                ~1
            else
                bufn_get32(rows, 2 * r + 1)
        ): int
        val valid =
            inside
                andalso ieq(bidi_mirror_codepoint(data, cp, 1), expected)
                andalso ieq(bidi_mirror_codepoint(data, cp, 2), cp)
                andalso ieq(bidi_mirror_codepoint(data, cp, 125), expected)
    in
        mirror_rows(n - 1, data, (i + 1), (errors + test_miss(valid)))
    end

fun check_mirror(): Nat =
    case+ bidi_mirrors_load(text_file_read(c_argv(1))) of
    | ~MirrorsRejected(error) => let
            val () = println!("event=mirror_load_failed")
        in
            1
        end
    | ~MirrorsLoaded(data) => let
            val+ BidiMirrors(rows, count) = data
            val errors =
                (let
                    val n = airlock_int(count)
                in
                    if n >= 0 then mirror_rows(n, data, 0, 0) else 1
                end): Nat
            val unchanged =
                ieq(bidi_mirror_codepoint(data, 65, 1), 65)
                    andalso ieq(bidi_mirror_codepoint(data, 64830, 1), 64830)
                    andalso ieq(bidi_mirror_codepoint(data, 64831, 1), 64831)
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
    if ine(c_argc(), 2) then
        exit(2)
    else if igt(run(), 0) then
        exit(1)
    else
        ()
