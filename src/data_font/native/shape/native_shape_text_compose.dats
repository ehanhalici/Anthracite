#include "data_font/native/shape/native_shape_internal.hats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_data.sats"
staload "data_text/arabic/marks/arabic_marks_types.sats"
staload "data_text/normalization/normalization_errors.sats"
staload "data_text/arabic/marks/arabic_marks_work.sats"
staload "data_font/native/shape/native_shape_text_work.sats"

fun composition{nb:nat}{im:nat | im <= nb}(
    b: !BufN(nb),
    info: SfntInfoOf(im),
    data: !NormalizationData,
    left: int,
    right: int
): int = let
    val a = normalization_info(data, left)
    and c = normalization_info(data, right)
in
    if ine(a.ccc, 0) orelse ieq(c.ccc, 0) then
        ~1
    else let
        val cp = normalization_compose_pair(data, left, right)
    in
        if ilt(cp, 0) orelse ieq(sfnt_map_n(b, info, cp), 0) then
            ~1
        else
            cp
    end
end

fun united(a: ArabicMarkUnit, b: ArabicMarkUnit, cp: int): ArabicMarkUnit =
    @{scalar = cp, start = imin(a.start, b.start), finish = imax(a.finish, b.finish)}

(* Scalar i (< n) joins the composed prefix of o <= i scalars: either it merges into the
   previous one (o stays) or it is appended at o <= i (o+1). Every access is proven. *)
fun emit{nb:nat}{im:nat | im <= nb}{n,i,o:nat | i < n; o <= i}(
    b: !BufN(nb),
    info: SfntInfoOf(im),
    data: !NormalizationData,
    text: !ScalarTextOf(n),
    index: int(i),
    output: int(o)
): [p:nat | p <= i + 1] int(p) = let
    val unit = arabic_mark_unit(text, index)
in
    if output = 0 then let
        val () = arabic_mark_store(text, 0, unit)
    in
        1
    end else let
        val previous = arabic_mark_unit(text, output - 1)
        val cp = composition(b, info, data, previous.scalar, unit.scalar)
    in
        if ige(cp, 0) then let
            val () = arabic_mark_store(text, output - 1, united(previous, unit, cp))
        in
            output
        end else let
            val () = arabic_mark_store(text, output, unit)
        in
            output + 1
        end
    end
end

fun walk{nb:nat}{im:nat | im <= nb}{n,i,o:nat | i <= n; o <= i} .<n-i>. (
    b: !BufN(nb),
    info: SfntInfoOf(im),
    data: !NormalizationData,
    text: !ScalarTextOf(n),
    count: int(n),
    index: int(i),
    output: int(o)
): [p:nat | p <= n] int(p) =
    if index >= count then
        output
    else let
        val next = emit(b, info, data, text, index, output)
    in
        walk(b, info, data, text, count, index + 1, next)
    end

implement native_shape_text_compose(b, info, data, text) = let
    val bound = sfnt_info_bind(info, bufn_len(b))
    val count = walk(b, bound, data, text, scalar_count(text), 0, 0)
    val+ ~ScalarText(values, starts, ends, old, errors) = text
in
    ArabicMarksReady(scalar_text_of(values, starts, ends, count, errors))
end
