#include "data_font/native/shape/native_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_data.sats"
staload "data_text/arabic/marks/arabic_marks_types.sats"
staload "data_text/normalization/normalization_errors.sats"
staload "data_text/arabic/marks/arabic_marks_work.sats"
staload "data_font/native/shape/native_shape_text_work.sats"

(* The composite of the pair when the face maps it, ~1 when the pair does not compose. *)
fn composition{l,r:int}(
    dir: !SfntCharMap,
    data: !NormalizationData,
    left: int(l),
    right: int(r)
):<1> [c:int | c >= ~1] int(c) = let
    val a = normalization_info_of(data, left)
    and c = normalization_info_of(data, right)
in
    if ine(a.ccc, 0) orelse ieq(c.ccc, 0) then
        ~1
    else let
        val cp = normalization_compose_pair_of(data, left, right)
    in
        if cp < 0 then
            ~1
        else if sfnt_map_direct(dir, cp) = 0 then
            ~1
        else
            cp
    end
end

fn united(a: ArabicMarkUnit, b: ArabicMarkUnit, cp: Nat):<> ArabicMarkUnit =
    @{scalar = cp, start = min(a.start, b.start), finish = max(a.finish, b.finish)}

(* Scalar i (< n) joins the composed prefix of o <= i scalars: either it merges into the
   previous one (o stays) or it is appended at o <= i (o+1). Every access is proven. *)
fn emit{n,i,o:nat | i < n; o <= i; 4 * n <= SZ_MAX}(
    dir: !SfntCharMap,
    data: !NormalizationData,
    text: !ScalarTextOf(n),
    index: int(i),
    output: int(o)
):<1> [p:nat | p <= i + 1] int(p) = let
    val unit = arabic_mark_unit(text, index)
in
    if output = 0 then let
        val () = arabic_mark_store(text, 0, unit)
    in
        1
    end else let
        val previous = arabic_mark_unit(text, output - 1)
        (* The units' scalars, as the text holds them (arabic_mark_unit reads the same words). *)
        val cp =
            composition(dir, data, scalar_value_at(text, output - 1), scalar_value_at(text, index))
    in
        if cp >= 0 then let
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

fun walk{n,i,o:nat | i <= n; o <= i; 4 * n <= SZ_MAX} .<n-i>. (
    dir: !SfntCharMap,
    data: !NormalizationData,
    text: !ScalarTextOf(n),
    count: int(n),
    index: int(i),
    output: int(o)
):<1> [p:nat | p <= n] int(p) =
    if index >= count then
        output
    else let
        val next = emit(dir, data, text, index, output)
    in
        walk(dir, data, text, count, index + 1, next)
    end

implement native_shape_text_compose(dir, data, text) = let
    val count = walk(dir, data, text, scalar_count(text), 0, 0)
    val+ ~ScalarText(values, starts, ends, old, errors) = text
in
    ArabicMarksReady(scalar_text_of(values, starts, ends, count, errors))
end
