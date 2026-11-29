#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_validation.sats"

fun header_word{c:nat | 32 <= c}{i:nat | i < 8}(b: !BufN(c), i: int(i)): int = bufn_get32(b, i)

implement normalization_header_read(bytes) =
    if bufn_capacity(bytes) >= 32 then
        @{
            rows = header_word(bytes, 2),
            mappings = header_word(bytes, 3),
            pairs = header_word(bytes, 4),
            expansion = header_word(bytes, 5),
            depth = header_word(bytes, 6)
        }
    else
        @{rows = 0, mappings = 0, pairs = 0, expansion = 0, depth = 0}

(* The header must account for every word: rows, then mappings, then pairs. *)
fun sizes_valid(size: int, h: NormalizationHeader): bool = let
    val words = idiv(size, 4)
    val payload = isub(words, NORMALIZATION_HEADER_WORDS)
in
    if ile(h.rows, 0)
        orelse ilt(h.mappings, 0)
        orelse ilt(h.pairs, 0)
        orelse igt(h.rows, idiv(payload, NORMALIZATION_ROW_WORDS))
    then
        false
    else let
        val after_rows = isub(payload, imul(h.rows, NORMALIZATION_ROW_WORDS))
    in
        if igt(h.mappings, after_rows) then
            false
        else let
            val pair_words = isub(after_rows, h.mappings)
        in
            ieq(imod(pair_words, 3), 0) andalso ieq(h.pairs, idiv(pair_words, 3))
        end
    end
end

(* Capacity proves the header offsets; the length is what the header must describe. *)
fun fields_valid{c:nat | 32 <= c}(b: !BufN(c), h: NormalizationHeader): bool =
    ige(bufn_len(b), imul(NORMALIZATION_HEADER_WORDS, 4))
        andalso ieq(imod(bufn_len(b), 4), 0)
        andalso ieq(header_word(b, 0), NORMALIZATION_MAGIC)
        andalso ieq(header_word(b, 1), NORMALIZATION_VERSION)
        andalso ieq(header_word(b, 7), 0)
        andalso sizes_valid(bufn_len(b), h)
        andalso ige(h.depth, 1)
        andalso ile(h.depth, iadd(h.rows, 1))
        andalso ige(h.expansion, 3)
        andalso ile(h.expansion, idiv(NORMALIZATION_WORK_LIMIT, iadd(h.depth, 1)))

implement normalization_header_valid(bytes, h) =
    if bufn_capacity(bytes) >= 32 then
        fields_valid(bytes, h)
    else
        false
