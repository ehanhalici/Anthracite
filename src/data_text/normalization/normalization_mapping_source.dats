#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/source/text_source.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/normalization/normalization_source.sats"

fn known_tag{p,e:nat | p <= e}(source: !Buf, start: int(p), finish: int(e)):<1> bool =
    text_token_is(source, start, finish, "font")
        orelse text_token_is(source, start, finish, "noBreak")
        orelse text_token_is(source, start, finish, "initial")
        orelse text_token_is(source, start, finish, "medial")
        orelse text_token_is(source, start, finish, "final")
        orelse text_token_is(source, start, finish, "isolated")
        orelse text_token_is(source, start, finish, "circle")
        orelse text_token_is(source, start, finish, "super")
        orelse text_token_is(source, start, finish, "sub")
        orelse text_token_is(source, start, finish, "vertical")
        orelse text_token_is(source, start, finish, "wide")
        orelse text_token_is(source, start, finish, "narrow")
        orelse text_token_is(source, start, finish, "small")
        orelse text_token_is(source, start, finish, "square")
        orelse text_token_is(source, start, finish, "fraction")
        orelse text_token_is(source, start, finish, "compat")

(* "<tag> scalars": the tag lies in (start, closing) and the scalars start after the blanks that
   follow the '>'. A tag with no '>' before the field end is invalid (its start is unused). The
   position after start is finish - ((finish - start) - 1), a difference of naturals. *)
fn compatibility_header{p,e:nat | p < e}(
    source: !Buf,
    start: int(p),
    finish: int(e)
):<1> NormalizationMappingHeader(e) = let
    val tag = finish - ((finish - start) - 1)
    val closing = text_find_span(source, tag, finish, 62)
in
    if closing < finish then let
        val mapped = text_skip_span(source, finish - ((finish - closing) - 1), finish)
    in
        @{
            kind = CompatibilityMapping(),
            start = mapped,
            valid = known_tag(source, tag, closing) andalso mapped < finish
        }
    end else
        @{kind = CompatibilityMapping(), start = finish, valid = false}
end

implement normalization_mapping_header(source, start, finish) =
    if start = finish then
        @{kind = NoMapping(), start = start, valid = true}
    else if buf_peek(source, start) != CHAR_LT then
        @{kind = CanonicalMapping(), start = start, valid = true}
    else
        compatibility_header(source, start, finish)
