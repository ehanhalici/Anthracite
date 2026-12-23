#include "text/arabic/marks/arabic_marks_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_text_scan.hats"
staload "foundation/arith.sats"
#include "./../../../support/test_scalar_text.hats"

fun marks_fixture_failed(): int = anth_die_int()

fun copy{c,n,i:nat} .<n>. (left: int(n), source: string, b: !BufN(c), index: int(i)): void =
    if left = 0 then
        ()
    else if index < bufn_capacity(b) then let
        val () = bufn_set(b, index, cstr_byte(source, index))
    in
        copy(left - 1, source, b, index + 1)
    end else
        ()

fun words{d,n,i:nat} .<n>. (
    left: int(n),
    b: !Buf,
    p: int,
    en: int,
    output: !BufN(d),
    index: int(i)
): int =
    if ige(test_text_skip_space(b, p, en), en) then
        index
    else if left = 0 then
        marks_fixture_failed()
    else if 4 * index + 4 <= bufn_capacity(output) then let
        var next: int = test_text_skip_space(b, p, en)
        val cp = test_text_hex(b, next, en)
        val () = bufn_set32(output, index, airlock_int(cp))
    in
        words(left - 1, b, next, en, output, index + 1)
    end else
        index

implement marks_test_words(source) = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val length = (
        case+ strlen_of(source) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    val bn = bufn_make(max(length, 1))
in
    let
        val () = copy(length, source, bn, 0)
        var b = buf_index_close(bn)
        val () = buf_extend(b, length)
        val output = bufn_make(max(length * 4, 1))
        val count = words(length + 1, b, 0, length, output, 0)
        val total = airlock_int(count * 4)
    in
        if total >= 0 then let
            var output = buf_index_close(output)
            val () = buf_extend(output, total)
            and () = buf_free(b)
        in
            output
        end else let
            val () = bufn_free(output)
            val () = buf_free(b)
            val () = println!("event=test_fixture status=rejected reason=negative_size")
        in
            anth_die_box()
        end
    end
end

fun spans{c,d,n,i:nat} .<n>. (left: int(n), starts: !BufN(c), ends: !BufN(d), index: int(i)): void =
    if left = 0 then
        ()
    else if 4 * index + 4 <= bufn_capacity(starts) then (
        if 4 * index + 4 <= bufn_capacity(ends) then let
            val () = bufn_set32(starts, index, index * 4)
            val () = bufn_set32(ends, index, (index + 1) * 4)
        in
            spans(left - 1, starts, ends, index + 1)
        end else
            ()
    ) else
        ()

fun column{k:nat}(k: int(k)): [c:nat | k <= c] BufN(c) =
    if k > 0 then bufn_make(k) else bufn_make(1)

implement marks_test_source(source) = let
    val values = buf_index_open(marks_test_words(source))
    val count = bufn_len(values) / 4
    val starts = column(4 * count)
    and ends = column(4 * count)
    val () = spans(count, starts, ends, 0)
in
    scalar_text_of(values, starts, ends, count, 0)
end
