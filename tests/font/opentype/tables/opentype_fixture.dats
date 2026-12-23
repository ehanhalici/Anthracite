#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "data_text/source/text_source.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "data_font/opentype/tables/opentype_device.sats"
staload "font/resources/font_fixture.sats"
staload "font/opentype/tables/opentype_fixture.sats"
#include "font/opentype/tables/opentype_doors.hats"
#include "support/test_text_scan.hats"

fun fixture_exhausted(): int = anth_die_int()

fun copy{c,n,i:nat} .<n>. (n: int(n), s: string, b: !BufN(c), i: int(i)): void =
    if n = 0 then
        ()
    else if i < bufn_capacity(b) then let
        val () = bufn_set(b, i, cstr_byte(s, i))
    in
        copy(n - 1, s, b, i + 1)
    end else
        ()

fun words{fuel:nat} .<fuel>. (
    fuel: int(fuel),
    source: !Buf,
    p: int,
    en: int,
    b: !Buf,
    count: int
): int =
    if ige(test_text_skip_space(source, p, en), en) then
        count
    else if fuel = 0 then
        fixture_exhausted()
    else let
        var next: int = test_text_skip_space(source, p, en)
        val start = next
        val value = test_text_hex(source, next, en)
        val () =
            if ile(next, start) orelse ilt(value, 0) orelse igt(value, WORD16_MAX_VALUE) then let
                val failed = fixture_exhausted()
            in
                seen_int(airlock_int(failed)) (* exhausted() aborts; the int exists only to type the branch *)
            end else
                ()
        val () = fixture_put16(b, 8 + (count * 2), value)
    in
        words(fuel - 1, source, next, en, b, count + 1)
    end

fun append_after_header{m:nat}(dst: &Buf >> Buf, src: !BufN(m)): void = let
    val len = bufn_len(src)
in
    if len >= 8 then
        buf_append_range(dst, src, 8, len - 8)
    else
        ()
end

implement ot_fixture_append_tail(dst, src) = let
    val () = buf_index_borrow(src)
    val () = append_after_header(dst, src)
in
    buf_unindex_borrow(src)
end

implement ot_fixture_words(s) = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val n = (
        case+ strlen_of(s) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    val sn = bufn_make(max(n, 1))
    var b = buf_make(n + 8)
in
    let
        val () = copy(n, s, sn, 0)
        var source = buf_index_close(sn)
        val () = buf_extend(source, n)
        val count = words(n + 1, source, 0, n, b, 0)
        val () = buf_free(source)
        val total = airlock_int(8 + (count * 2))
    in
        if total >= 0 then let
            val () = buf_extend(b, total)
        in
            b
        end else let
            val () = buf_free(b)
            val () = println!("event=test_fixture status=rejected reason=negative_size")
        in
            anth_die_box()
        end
    end
end

implement ot_fixture_span(b) = ot_test_span_from(b, 8)

implement ot_fixture_put16(b, p, v) = fixture_put16(b, 8 + p, v)

(* A word of a span of the unindexed image (moved from opentype_reader, whose src callers all read
   indexed spans): the span is bound to the image and the word to the span by one comparison each; a
   word outside either is ok=false with the value 0. *)
fn word_bound{n:nat}(b: !BufN(n), s0: OtSpan, at: int): OtWordRead = let
    val s = ot_span_lift(s0)
    val m = bufn_len(b)
in
    if ot_span_in(m, s) then
        ot_u16_row(b, s, airlock_int(at))
    else
        OT_WORD_MISS
end

fn ot_word16(b: !Buf, s: OtSpan, at: int): OtWordRead = let
    val () = buf_index_borrow(b)
    val r = word_bound(b, s, at)
    val () = buf_unindex_borrow(b)
in
    r
end

implement ot_fixture_word16(b, s, at) = let
    val w = ot_word16(b, s, at)
in
    w.value
end

implement ot_fixture_read16(b, p) = let
    val w = ot_word16(b, ot_fixture_span(b), p)
in
    if w.ok then w.value else 0 - 1
end

implement ot_fixture_glyph(value) = let
    val v = airlock_int(value)
in
    if v < 0 then
        65535
    else if v > 65535 then
        65535
    else
        v
end

implement ot_fixture_reject_coverage(b, s, glyphs) = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then (
        case+ ot_coverage_parse(b, s, g) of
        | ~CoverageRejected(e) => 0
        | ~CoverageAccepted(c) => 1
    ) else
        0
end

implement ot_fixture_reject_class(b, s, glyphs) = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then (
        case+ ot_classdef_parse(b, s, g) of
        | ~ClassRejected(e) => 0
        | ~ClassAccepted(c) => 1
    ) else
        0
end

implement ot_fixture_reject_device(b, s) =
    case+ ot_device_parse(b, s) of
    | ~DeviceRejected(e) => 0
    | ~DeviceAccepted(d) => 1
    | ~DeviceVariation(a, b) => 1
