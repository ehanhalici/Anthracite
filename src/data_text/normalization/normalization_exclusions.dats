#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef NORMALIZATION_DRAFT_EXCLUDE_MASK_INITIAL_BYTES = 1114112

staload "mem.sats"
staload "airlock.sats"
staload "data_text/source/text_source.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/normalization/normalization_exclusions.sats"

(* 1: the file is rejected (a line scan that does not advance exhausts its budget). *)
fun exclusion_exhausted(): int = 1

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

fun exclusion_row(source: !Buf, start: int, finish: int, mask: !BufN(1114112)): bool = let
    val semicolon = text_find_byte(source, start, finish, 59)
    val field = text_skip_space(source, iadd(semicolon, 1), finish)
in
    if not(text_token_is(source, field, finish, "Full_Composition_Exclusion")) then
        true
    else let
        var position: int = start
        val first = airlock_int(text_hex(source, position, semicolon))
        val last = airlock_int(
            if ieq(buf_peek(source, position), CHAR_DOT) then let
                val () = position := iadd(position, 2)
            in
                text_hex(source, position, semicolon)
            end else
                first
        )
    in
        if first < 0 then
            false
        else if last < first then
            false
        else if last >= 1114112 then
            false
        else if ine(text_skip_space(source, position, semicolon), semicolon) then
            false
        else let
            val () = fill_range(mask, first, last + 1)
        in
            true
        end
    end
end

fun lines{n:nat} .<n>. (n: int(n), source: !Buf, mask: !BufN(1114112), p: int): int =
    if ige(p, buf_len(source)) then
        0
    else if n = 0 then
        exclusion_exhausted()
    else let
        val finish = text_line_end(source, p, buf_len(source))
        val start = text_skip_space(source, p, finish)
        val comment = ige(start, finish) orelse ieq(buf_peek(source, start), CHAR_HASH)
        val valid = comment orelse exclusion_row(source, start, finish, mask)
    in
        if not(valid) then
            1
        else
            lines(n - 1, source, mask, iadd(finish, 1))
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

fun apply{n:nat} .<n>. (n: int(n), draft: !NormalizationDraft, mask: !BufN(1114112), i: int): void =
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
        apply(n - 1, draft, mask, iadd(i, 1))
    end

implement normalization_draft_exclude(draft, source) = let
    val mask = bufn_make(NORMALIZATION_DRAFT_EXCLUDE_MASK_INITIAL_BYTES)
    val len = airlock_int(buf_len(source))
    val valid =
        if len >= 0 then
            ieq(lines(len + 1, source, mask, 0), 0)
        else
            false
    val () =
        if valid then
            apply(normalization_draft_count(draft), draft, mask, 0)
        else
            ()
    val () = bufn_free(mask)
in
    valid andalso normalization_draft_valid(draft)
end
