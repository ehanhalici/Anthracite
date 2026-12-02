#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_hangul.sats"

#define HANGUL_SYLLABLE_BASE 44032
#define HANGUL_LEADING_BASE 4352
#define HANGUL_VOWEL_BASE 4449
#define HANGUL_TRAILING_BASE 4519
#define HANGUL_VOWEL_COUNT 21
#define HANGUL_TRAILING_COUNT 28
#define HANGUL_SYLLABLES_PER_LEADING 588
#define HANGUL_SYLLABLE_LIMIT 55204
#define HANGUL_LEADING_LIMIT 4371
#define HANGUL_VOWEL_LIMIT 4470
#define HANGUL_TRAILING_LIMIT 4547

(* The module's one scalar gate: a scalar handed in as a plain int (the faces below whose
   callers do not index it yet) is lifted here, once; airlock_int states nothing, so every
   use below still tests the range it needs. *)
fn scalar_gate(cp: int):<> [v:int] int(v) = airlock_int(cp)

implement normalization_hangul_syllable(cp) =
    cp >= HANGUL_SYLLABLE_BASE andalso cp < HANGUL_SYLLABLE_LIMIT

(* index = cp - base of a syllable (0 <= index < 11172). *)
fn syllable_parts{i:nat | i < 11172}(index: int(i)):<> HangulParts = let
    val trailing = index % HANGUL_TRAILING_COUNT
    val leading = index / HANGUL_SYLLABLES_PER_LEADING
    val vowel = (index % HANGUL_SYLLABLES_PER_LEADING) / HANGUL_TRAILING_COUNT
in
    @{
        first = HANGUL_LEADING_BASE + leading,
        second = HANGUL_VOWEL_BASE + vowel,
        third = HANGUL_TRAILING_BASE + trailing,
        count = (if trailing = 0 then 2 else 3)
    }
end

implement normalization_hangul_parts_of(cp) =
    if cp >= HANGUL_SYLLABLE_BASE then (
        if cp < HANGUL_SYLLABLE_LIMIT then
            syllable_parts(cp - HANGUL_SYLLABLE_BASE)
        else
            @{first = cp, second = 0, third = 0, count = 0}
    ) else
        @{first = cp, second = 0, third = 0, count = 0}

implement normalization_hangul_parts(cp) = normalization_hangul_parts_of(scalar_gate(cp))

(* A leading jamo and a vowel jamo: the LV syllable. *)
fn leading_vowel{l,r:int}(left: int(l), right: int(r)):<> [c:int | c >= ~1] int(c) =
    if left < HANGUL_LEADING_BASE then
        ~1
    else if left >= HANGUL_LEADING_LIMIT then
        ~1
    else if right < HANGUL_VOWEL_BASE then
        ~1
    else if right >= HANGUL_VOWEL_LIMIT then
        ~1
    else
        HANGUL_SYLLABLE_BASE
            + ((left - HANGUL_LEADING_BASE) * HANGUL_VOWEL_COUNT + (right - HANGUL_VOWEL_BASE))
                * HANGUL_TRAILING_COUNT

(* An LV syllable and a trailing jamo: the LVT syllable. *)
fn syllable_trailing{l,r:int}(left: int(l), right: int(r)):<> [c:int | c >= ~1] int(c) =
    if left < HANGUL_SYLLABLE_BASE then
        ~1
    else if left >= HANGUL_SYLLABLE_LIMIT then
        ~1
    else if (left - HANGUL_SYLLABLE_BASE) % HANGUL_TRAILING_COUNT != 0 then
        ~1
    else if right <= HANGUL_TRAILING_BASE then
        ~1
    else if right >= HANGUL_TRAILING_LIMIT then
        ~1
    else
        left + (right - HANGUL_TRAILING_BASE)

implement normalization_hangul_compose_of(left, right) = let
    val lv = leading_vowel(left, right)
in
    if lv >= 0 then
        lv
    else
        syllable_trailing(left, right)
end

implement normalization_hangul_compose(left, right) =
    normalization_hangul_compose_of(scalar_gate(left), scalar_gate(right))

implement normalization_leaf_info_of(cp) = let
    val parts = normalization_hangul_parts_of(cp)
    val leaf = parts.count = 0
    val size = if leaf then 1 else parts.count
in
    @{
        cp = cp,
        ccc = 0,
        kind = NoMapping(),
        offset = 0,
        count = 0,
        depth = (if leaf then 0 else 1),
        canonical = size,
        compatibility = size,
        excluded = false
    }
end

implement normalization_leaf_info(cp) = normalization_leaf_info_of(scalar_gate(cp))
