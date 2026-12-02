#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef NORMALIZATION_DRAFT_EXCLUDE_MASK_INITIAL_BYTES = 1114112

staload "mem.sats"
staload "data_text/source/text_source.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/normalization/normalization_exclusions.sats"

(* The mask has one byte per scalar (1114112); a validated range [first, last]
   is filled at proven offsets. *)
fun fill_range{i,e:nat | i <= e; e <= 1114112} .<e-i>. (
    mask: !BufN(1114112),
    i: int(i),
    e: int(e)
): void =
    if i >= e then
        ()
    else let
        val () = bufn_set(mask, i, 1)
    in
        fill_range(mask, i + 1, e)
    end

(* first..last is a range of scalars ending at the semicolon (blanks aside): filled in the mask. *)
fun range_end{f,l:int}{q,e:nat | q <= e}(
    source: !Buf,
    first: int(f),
    last: int(l),
    q: int(q),
    semicolon: int(e),
    mask: !BufN(1114112)
): bool =
    if first < 0 then
        false
    else if last < first then
        false
    else if last >= 1114112 then
        false
    else if text_skip_span(source, q, semicolon) != semicolon then
        false
    else let
        val () = fill_range(mask, first, last + 1)
    in
        true
    end

(* The range "first[..last]" of [start, semicolon] covers scalars only, ends at the semicolon (blanks
   aside) and is filled in the mask; any other range rejects the file. *)
fn exclusion_range{p,e:nat | p <= e; e <= SZ_MAX}(
    source: !Buf,
    start: int(p),
    semicolon: int(e),
    mask: !BufN(1114112)
): bool = let
    val @(first, q) = text_hex_span(source, start, semicolon)
in
    if first < 0 then
        false
    else if buf_peek(source, q) != CHAR_DOT then
        range_end(source, first, first, q, semicolon, mask)
    else if q + 2 <= semicolon then let
        val @(last, r) = text_hex_span(source, q + 2, semicolon)
    in
        range_end(source, first, last, r, semicolon, mask)
    end else
        false
end

(* A row of another property is ignored; a Full_Composition_Exclusion row must hold a range. *)
fn exclusion_row{p,e:nat | p <= e; e <= SZ_MAX}(
    source: !Buf,
    start: int(p),
    finish: int(e),
    mask: !BufN(1114112)
): bool = let
    val semicolon = text_find_span(source, start, finish, 59)
in
    if semicolon >= finish then
        true
    else if not(text_token_is(
        source,
        text_skip_span(source, semicolon + 1, finish),
        finish,
        "Full_Composition_Exclusion"
    ))
    then
        true
    else
        exclusion_range(source, start, semicolon, mask)
end

(* The lines of [p, len) until the first rejected row: the remaining span len - p is the measure. *)
fun lines{len,p:nat | p <= len; len <= SZ_MAX} .<len-p>. (
    len: int(len),
    source: !Buf,
    mask: !BufN(1114112),
    p: int(p)
): bool =
    if p >= len then
        true
    else let
        val finish = text_line_span(source, p, len)
        val start = text_skip_span(source, p, finish)
        val comment = start >= finish orelse buf_peek(source, start) = CHAR_HASH
    in
        if not(comment orelse exclusion_row(source, start, finish, mask)) then
            false
        else if finish < len then
            lines(len, source, mask, finish + 1)
        else
            true
    end

(* A value outside 0..1114111 is no scalar, so it is not in the exclusion set. *)
fun excluded_at(mask: !BufN(1114112), cp: int): bool = let
    val k = airlock_int(cp)
in
    if k >= 0 then (
        if k < 1114112 then
            igt(bufn_get(mask, k), 0)
        else
            false
    ) else
        false
end

fun apply{n,i:nat | i + n <= SZ_MAX} .<n>. (
    n: int(n),
    draft: !NormalizationDraft,
    mask: !BufN(1114112),
    i: int(i)
): void =
    if n = 0 then
        ()
    else let
        val row = normalization_draft_row(draft, i)
        val updated = @{
            cp = row.cp,
            ccc = row.ccc,
            kind = row.kind,
            offset = row.offset,
            count = row.count,
            depth = row.depth,
            canonical = row.canonical,
            compatibility = row.compatibility,
            excluded = excluded_at(mask, row.cp)
        }
        val () = normalization_draft_update(draft, i, updated)
    in
        apply(n - 1, draft, mask, i + 1)
    end

implement normalization_draft_exclude(draft, source) = let
    val mask = bufn_make(NORMALIZATION_DRAFT_EXCLUDE_MASK_INITIAL_BYTES)
    val valid = lines(buf_len(source), source, mask, 0)
    val () =
        if valid then
            apply(normalization_draft_count(draft), draft, mask, 0)
        else
            ()
    val () = bufn_free(mask)
in
    valid andalso normalization_draft_valid(draft)
end
