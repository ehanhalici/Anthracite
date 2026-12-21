#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_engine.sats"
staload "data_text/normalization/normalization_data.sats"

(* Scalar i joins the starter s it combined with; the output index o never passes i, and the
   starter s (or ~1) is always below o, so every access below is proven. *)
fn merge{n,i,s:nat | i < n; s < n}(
    text: !ScalarTextOf(n),
    i: int(i),
    s: int(s),
    combined: UnicodeScalar
):<!wrt> void =
    scalar_put_at(
        text,
        s,
        combined,
        min(scalar_start_at(text, s), scalar_start_at(text, i)),
        max(scalar_end_at(text, s), scalar_end_at(text, i))
    )

fun compose{n:nat}{i,o:nat | i <= n; o <= i}{s:int | ~1 <= s; s < o} .<n-i>. (
    data: !NormalizationData,
    text: !ScalarTextOf(n),
    n: int(n),
    i: int(i),
    o: int(o),
    s: int(s),
    previous: NormCcc
):<1> [m:nat | m <= n] int(m) =
    if i >= n then
        o
    else let
        val count = scalar_count(text) (* its type bounds i + 1 *)
        val cp = scalar_value_at(text, i)
        val entry = normalization_entry_of(data, cp)
        val ccc = entry.ccc
        (* what the scalar makes with the last starter, when nothing between the two blocks it *)
        val combined = (
            if s < 0 then
                ~1
            else if previous = 0 orelse previous < ccc then
                normalization_compose_pair_of(data, scalar_value_at(text, s), cp)
            else
                ~1
        ): [c:int | ~1 <= c; c < UNICODE_SCALARS; c < 0 || s >= 0] int(c)
    in
        if combined >= 0 then let
            val () = merge(text, i, s, combined)
        in
            compose(data, text, n, i + 1, o, s, previous)
        end else let
            val () = scalar_put_at(text, o, cp, scalar_start_at(text, i), scalar_end_at(text, i))
        in
            if ccc = 0 then
                compose(data, text, n, i + 1, o + 1, o, ccc)
            else
                compose(data, text, n, i + 1, o + 1, s, ccc)
        end
    end

implement normalization_compose(data, text) = let
    val+ ~NormalText(ordered) = text
    val kept = compose(data, ordered, scalar_count(ordered), 0, 0, ~1, 0)
in
    scalar_text_first(ordered, kept)
end

implement normalization_finish(text) = let
    val+ ~NormalText(ordered) = text
in
    ordered
end
