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
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequences.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/resources/font_fixture.sats"
staload "font/opentype/substitution/gsub_sequence_contracts.sats"
#include "font/opentype/substitution/gsub_sequences_holder.hats"

fun gsub_sequences_parse_t{kind:int}(
    b: !Buf,
    span: OtSpan,
    glyphs: int,
    domain: GsubSequenceDomain(kind)
): GsubSequencesRead(kind) = let
    val () = buf_index_borrow(b)
    val r = gsub_sequences_parse(b, span, glyphs, domain)
    val () = buf_unindex_borrow(b)
in
    r
end

(* Test-side reader: an out-of-range index answers ~1, which no fixture glyph equals. *)
fun seq_glyph(b: !Buf, v: GsubSequenceView, i: int): int = let
    val w = v
    and k = airlock_int(i)
in
    if k >= 0 then (
        if k < w.count then
            gsub_sequence_glyph(b, w, k)
        else
            ~1
    ) else
        ~1
end

fun capacity(b: !Buf, t: !GsubSequences(2)): Nat = let
    val+ GsubSequences(info) = t
    var remaining: WorkLeft = 2
in
    case+ gsub_sequences_validate(b, info, GsubMultiple(), remaining) of
    | ~None_vt() => 1
    | ~Some_vt(e) =>
        case+ e.reason of
        | OtCapacity() => 0
        | OtBounds() => 1
        | OtFormat() => 1
        | OtGlyphDomain() => 1
        | OtOrder() => 1
        | OtCoverageIndex() => 1
        | OtPadding() => 1
        | OtReference() => 1
        | OtUnsupported() => 1
end

fun glyphs{n:nat} .<n>. (n: int(n), b: !Buf, v: GsubSequenceView, i: int, acc: Nat): Nat =
    if n = 0 then
        acc
    else let
        val g = seq_glyph(b, v, i)
    in
        glyphs(n - 1, b, v, (i + 1), (acc + test_miss(ieq(g, 0))))
    end

fun multiple(b: !Buf): Nat =
    case+ gsub_sequences_parse_t(b, ot_fixture_span(b), 1, GsubMultiple()) of
    | ~SequencesRejected(e) => 1
    | ~SequencesAccepted(t) => let
            val v = gsub_sequences_query(b, t, 0)
            val errors = (
                if not(gsub_sequence_matched(v.found)) orelse ine(v.count, WORD16_MAX_VALUE) then
                    1
                else
                    glyphs(WORD16_MAX_VALUE, b, v, 0, 0)
            ): Nat
            val work = capacity(b, t)
            val () = gsub_sequences_dispose(t)
        in
            (errors + (work))
        end

fun alternate(b: !Buf): Nat =
    case+ gsub_sequences_parse_t(b, ot_fixture_span(b), 1, GsubAlternate()) of
    | ~SequencesRejected(e) => 1
    | ~SequencesAccepted(t) => let
            val r = gsub_alternate_select(b, t, 0, WORD16_MAX_VALUE)
            val bad = gsub_alternate_select(b, t, 0, WORD16_MODULUS)
            val ok =
                gsub_sequence_matched(r.found)
                    andalso ieq(r.glyph, 0)
                    andalso not(gsub_sequence_matched(bad.found))
            val () = gsub_sequences_dispose(t)
        in
            if ok then 0 else 1
        end

implement sequence_test_stress() = let
    var b = ot_fixture_words("0001 0008 0001 000E 0001 0001 0000 FFFF")
    val () = buf_extend(b, 131094)
    val errors: Nat = multiple(b) + alternate(b)
    val () = buf_free(b)
in
    errors
end
