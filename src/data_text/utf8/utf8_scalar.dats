#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/utf8/utf8.sats"
#include "foundation/checked_ix.hats"

implement scalar_text_make(count, errors) = let
    val size = g1int2uint_int_size(count)
in
    ScalarText(
        mem_array_make_elt<UnicodeScalar>(size, 0),
        mem_array_make_elt<SourceOffset>(size, 0),
        mem_array_make_elt<SourceOffset>(size, 0),
        count,
        count,
        errors
    )
end

implement scalar_text_first(text, count) = let
    val+ ~ScalarText(values, starts, ends, room, old, errors) = text
in
    ScalarText(values, starts, ends, room, count, errors)
end

implement scalar_text_room(text) = let
    val+ ScalarText(values, starts, ends, room, count, errors) = text
in
    room
end

implement scalar_count(text) = let
    val+ ScalarText(values, starts, ends, room, count, errors) = text
in
    count
end

implement scalar_errors(text) = let
    val+ ScalarText(values, starts, ends, room, count, errors) = text
in
    errors
end

implement scalar_value_at(text, index) = let
    val+ ScalarText(values, starts, ends, room, count, errors) = text
in
    arrayptr_get_at<UnicodeScalar>(values, g1int2uint_int_size(index))
end

implement scalar_start_at(text, index) = let
    val+ ScalarText(values, starts, ends, room, count, errors) = text
in
    arrayptr_get_at<SourceOffset>(starts, g1int2uint_int_size(index))
end

implement scalar_end_at(text, index) = let
    val+ ScalarText(values, starts, ends, room, count, errors) = text
in
    arrayptr_get_at<SourceOffset>(ends, g1int2uint_int_size(index))
end

implement scalar_put_at(text, index, value, start, finish) = let
    val+ ScalarText(values, starts, ends, room, count, errors) = text
    val at = g1int2uint_int_size(index)
    val () = arrayptr_set_at<UnicodeScalar>(values, at, value)
    val () = arrayptr_set_at<SourceOffset>(starts, at, start)
in
    arrayptr_set_at<SourceOffset>(ends, at, finish)
end

implement scalar_value_read(text, index) =
    if index < 0 then
        ~1
    else if index >= scalar_count(text) then
        ~1
    else
        scalar_value_at(text, index)

(* offset - origin; one before the origin is logged under the column's name and read as 0. *)
fn rebased(site: string, offset: SourceOffset, origin: SourceOffset):<1> SourceOffset =
    if offset >= origin then
        offset - origin
    else let
        val () = int_range_rejected{0,SZ_MAX}(site, offset - origin)
    in
        0
    end

implement scalar_put_window(text, index, parent, source, origin) =
    scalar_put_at(
        text,
        index,
        scalar_value_at(parent, source),
        rebased("scalar_start_at", scalar_start_at(parent, source), origin),
        rebased("scalar_end_at", scalar_end_at(parent, source), origin)
    )

implement scalar_dispose(text) = let
    val+ ~ScalarText(values, starts, ends, room, count, errors) = text
    val size = g1int2uint_int_size(room)
    val () = mem_array_free<UnicodeScalar>(values, size)
    val () = mem_array_free<SourceOffset>(starts, size)
in
    mem_array_free<SourceOffset>(ends, size)
end
