#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_engine.sats"
staload "data_text/normalization/normalization_data.sats"

(* Reads scalar i; the output index o never passes i, and the starter s (or -1)
   is always below o, so every access below is proven. *)
fn merge{n,i,s:nat | i < n; s < n}(
    cols: !ScalarCols(n),
    i: int(i),
    s: int(s),
    combined: int
): void = let
    val+ ScalarCols(values, starts, ends) = cols
    val () = bufn_set32(values, s, combined)
    val () = bufn_set32(starts, s, imin(bufn_get32(starts, s), bufn_get32(starts, i)))
in
    bufn_set32(ends, s, imax(bufn_get32(ends, s), bufn_get32(ends, i)))
end

fn append{n,i,o:nat | i < n; o <= i}(
    cols: !ScalarCols(n),
    i: int(i),
    o: int(o),
    cp: int
): void = let
    val+ ScalarCols(values, starts, ends) = cols
    val start = bufn_get32(starts, i)
    val finish = bufn_get32(ends, i)
    val () = bufn_set32(values, o, cp)
    val () = bufn_set32(starts, o, start)
in
    bufn_set32(ends, o, finish)
end

fun compose
    {n:nat | n <= NORMALIZATION_TEXT_BOUND}
    {i,o:nat | i <= n; o <= i}
    {s:int | s < o}
    .<n-i>.
(
    data: !NormalizationData,
    cols: !ScalarCols(n),
    n: int(n),
    i: int(i),
    o: int(o),
    s: int(s),
    previous: int
): [m:nat | m <= n] int(m) =
    if i >= n then
        o
    else let
        val+ ScalarCols(values, starts, ends) = cols
        val cp = bufn_get32(values, i)
        val entry = normalization_entry_of(data, cp)
        val ccc = entry.ccc
    in
        if s >= 0 then (
            if ieq(previous, 0) orelse ilt(previous, ccc) then let
                val combined = normalization_compose_pair_of(data, bufn_get32(values, s), cp)
            in
                if combined >= 0 then let
                    val () = merge(cols, i, s, combined)
                in
                    compose(data, cols, n, i + 1, o, s, previous)
                end else let
                    val () = append(cols, i, o, cp)
                in
                    if ieq(ccc, 0) then
                        compose(data, cols, n, i + 1, o + 1, o, ccc)
                    else
                        compose(data, cols, n, i + 1, o + 1, s, ccc)
                end
            end else let
                val () = append(cols, i, o, cp)
            in
                if ieq(ccc, 0) then
                    compose(data, cols, n, i + 1, o + 1, o, ccc)
                else
                    compose(data, cols, n, i + 1, o + 1, s, ccc)
            end
        ) else let
            val () = append(cols, i, o, cp)
        in
            if ieq(ccc, 0) then
                compose(data, cols, n, i + 1, o + 1, o, ccc)
            else
                compose(data, cols, n, i + 1, o + 1, s, ccc)
        end
    end

implement normalization_compose(data, text) = let
    val+ ~NormalText(cols, n, errors) = text
    val actual = compose(data, cols, n, 0, 0, ~1, 0)
    val+ ~ScalarCols(values, starts, ends) = cols
in
    scalar_text_of(values, starts, ends, actual, errors)
end

implement normalization_finish(text) = let
    val+ ~NormalText(cols, n, errors) = text
    val+ ~ScalarCols(values, starts, ends) = cols
in
    scalar_text_of(values, starts, ends, n, errors)
end
