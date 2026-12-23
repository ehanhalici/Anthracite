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
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/resources/font_fixture.sats"
staload "font/opentype/substitution/gsub_ligature_contracts.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
#include "font/opentype/substitution/gsub_ligatures_holder.hats"

fun gsub_ligatures_parse_t(b: !Buf, span: OtSpan, glyphs: int): GsubLigaturesRead = let
    val () = buf_index_borrow(b)
    val r = gsub_ligatures_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun work(b: !Buf, t: !GsubLigatures): Nat = let
    val+ GsubLigatures(info) = t
    var remaining: WorkLeft = 1
in
    case+ gsub_ligatures_validate(b, info, remaining) of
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

fun matched{n:nat}(b: !Buf, t: !GsubLigatures, input: !BufN(n)): Nat = let
    val r = gsub_ligatures_match(b, t, input, WORD16_MAX_VALUE, 0)
    val short = gsub_ligatures_match(b, t, input, 65534, 0)
    val offset = gsub_ligatures_match(b, t, input, WORD16_MAX_VALUE, 1)
in
    if r.matched
        andalso ieq(r.glyph, 1)
        andalso ieq(r.components, WORD16_MAX_VALUE)
        andalso not(short.matched)
        andalso not(offset.matched)
    then
        0
    else
        1
end

fun budget{n:nat}(b: !Buf, t: !GsubLigatures, input: !BufN(n)): Nat = let
    var remaining: WorkLeft = 1
    val r = gsub_ligatures_query(b, t, input, WORD16_MAX_VALUE, 0, remaining)
    val exhausted =
        case+ r.status of
        | LigatureBudget() => true
        | LigatureHit() => false
        | LigatureMiss() => false
        | LigatureTableOutside() => false
        | LigatureOffsetOutside() => false
        | LigatureRuleOutside() => false
    val+ GsubLigatures(info) = t
in
    if exhausted
        andalso not(r.result.matched)
        andalso ieq(remaining, 0)
        andalso ieq(info.maximum, WORD16_MAX_VALUE)
    then
        0
    else
        1
end

fun poke{n:nat}(b: !BufN(n)): void =
    if bufn_capacity(b) >= 262140 then
        bufn_set32(b, 65534, 1)
    else
        ()

fun parsed(b: !Buf): Nat =
    case+ gsub_ligatures_parse_t(b, ot_fixture_span(b), 2) of
    | ~LigaturesRejected(e) => 1
    | ~LigaturesAccepted(t) => let
            val input = bufn_make(262140)
            val errors: Nat = matched(b, t, input) + work(b, t) + budget(b, t, input)
            val () = poke(input)
            val bad = gsub_ligatures_match(b, t, input, WORD16_MAX_VALUE, 0)
            val () = bufn_free(input)
            and () = gsub_ligatures_dispose(t)
        in
            (errors + test_miss(~(bad.matched)))
        end

fun match_code(s: GsubLigatureMatchStatus): int =
    case+ s of
    | LigatureHit() => 0
    | LigatureMiss() => 1
    | LigatureBudget() => 2
    | LigatureTableOutside() => 3
    | LigatureOffsetOutside() => 4
    | LigatureRuleOutside() => 5

fun input_code(s: GsubLigatureInputStatus): int =
    case+ s of
    | LigationInputReady() => 0
    | LigationInputBudget() => 2
    | LigationInputTableOutside() => 3
    | LigationInputOffsetOutside() => 4

fun input_read{n,m:nat}(b: !BufN(n), info: GsubLigatureInfoOf(m)): int = let
    var remaining: WorkLeft = OT_LIGATURE_MATCH_BUDGET
in
    if info.image <= bufn_capacity(b) then let
        val r = gsub_ligature_info_input_in{n,m}(b, info, 0, remaining)
    in
        input_code(r.status)
    end else
        ~1
end

fun input_of(b: !Buf, t: !GsubLigatures): int = let
    val+ GsubLigatures(info) = t
    val () = buf_index_borrow(b)
    val code = input_read(b, info)
    val () = buf_unindex_borrow(b)
in
    code
end

(* The word at an offset changed after the parse; the match and the input bound say what the image no longer
   holds. The word is put back. *)
fun damaged{n:nat}(
    b: !Buf,
    t: !GsubLigatures,
    input: !BufN(n),
    at: int,
    old: int,
    match: int,
    bound: int
): Nat = let
    var remaining: WorkLeft = OT_LIGATURE_MATCH_BUDGET
    val () = ot_fixture_put16(b, at, WORD16_MAX_VALUE)
    val r = gsub_ligatures_query(b, t, input, 2, 0, remaining)
    val code = input_of(b, t)
    val () = ot_fixture_put16(b, at, old)
in
    test_miss(ieq(match_code(r.status), match) andalso ieq(code, bound))
end

(* The set offset is the word at 6, the rule count at 14, the rule offset at 16 and its component count at 20. *)
fun outside(): Nat = let
    val b = ot_fixture_words("0001 0008 0001 000E 0001 0001 0000 0001 0004 0001 0002 0001")
    val errors: Nat =
        case+ gsub_ligatures_parse_t(b, ot_fixture_span(b), 2) of
        | ~LigaturesRejected(e) => 1
        | ~LigaturesAccepted(t) => let
                val input = bufn_make(8)
                val () = bufn_set32(input, 0, 0)
                val () = bufn_set32(input, 1, 1)
                val held = damaged(b, t, input, 18, 1, 0, 0)
                val moved = damaged(b, t, input, 6, 14, 3, 3)
                val counted = damaged(b, t, input, 14, 1, 3, 3)
                val offset = damaged(b, t, input, 16, 4, 4, 4)
                val rule = damaged(b, t, input, 20, 2, 5, 3)
                val () = bufn_free(input)
                val () = gsub_ligatures_dispose(t)
            in
                (held + moved + counted + offset + rule): Nat
            end
    val () = buf_free(b)
in
    errors
end

implement ligature_test_stress() = let
    var b = ot_fixture_words("0001 0008 0001 000E 0001 0001 0000 0001 0004 0001 FFFF")
    val () = buf_extend(b, 131098)
    val errors: Nat = parsed(b) + outside()
    val () = buf_free(b)
in
    errors
end
