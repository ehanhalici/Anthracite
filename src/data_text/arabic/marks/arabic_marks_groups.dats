#include "data_text/arabic/marks/arabic_marks_internal.hats"
#include "mem_array.hats"

(* The end of the run of non-zero ccc that starts at index. *)
fun end_of{c,i:nat | i <= c; c <= ARABIC_MARKS_LIMIT} .<c-i>. (
    count: int(c),
    data: !NormalizationData,
    source: !ScalarTextOf(c),
    index: int(i)
):<1> [j:int | i <= j; j <= c] int(j) =
    if index >= count then
        index
    else let
        val info = normalization_info_of(data, scalar_value_at(source, index))
    in
        if ieq(info.ccc, 0) then
            index
        else
            end_of(count, data, source, index + 1)
    end

(* A scratch of exactly g positions; none for an empty group. *)
fn fresh{g:nat | g <= ARABIC_MARKS_LIMIT}(
    size: int(g)
):<1> [k:nat | g <= k] ArabicMarkScratchOf(k) =
    if size > 0 then
        ArabicMarkScratch(
            size,
            mem_array_make_elt<ArabicMarkSlot>(
                g1int2uint_int_size(size),
                @{
                    unit = @{scalar = 0, start = 0, finish = 0},
                    role = arabic_mark_role_code(MarkOther())
                }
            )
        )
    else
        ArabicMarkNoScratch()

implement arabic_mark_reserve(scratch, size) =
    case+ scratch of
    | ~ArabicMarkNoScratch() => fresh(size)
    | ~ArabicMarkScratch(capacity, room) =>
        if size <= capacity then
            ArabicMarkScratch(capacity, room)
        else let
            val () = mem_array_free<ArabicMarkSlot>(room, g1int2uint_int_size(capacity))
        in
            fresh(size)
        end

implement arabic_mark_scratch_free(scratch) =
    case+ scratch of
    | ~ArabicMarkNoScratch() => ()
    | ~ArabicMarkScratch(capacity, room) =>
        mem_array_free<ArabicMarkSlot>(room, g1int2uint_int_size(capacity))

(* The scratch is created on the first group of two or more marks (a group of one is in order and
   needs none) and grows only for a longer group, so a text without such a group allocates nothing. *)
fun walk{m,c,i:nat | i <= c; c <= ARABIC_MARKS_LIMIT} .<c-i>. (
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarTextOf(c),
    scratch: ArabicMarkScratchOf(m),
    index: int(i),
    count: int(c)
):<1> [k:nat] ArabicMarkScratchOf(k) =
    if index >= count then
        scratch
    else let
        val info = normalization_info_of(data, scalar_value_at(source, index))
    in
        if ieq(info.ccc, 0) then
            walk(data, mcm, source, scratch, index + 1, count)
        else let
            val finish = end_of(count, data, source, index + 1)
            val size = finish - index
        in
            if size <= 1 then
                walk(data, mcm, source, scratch, finish, count)
            else let
                val room = arabic_mark_reserve(scratch, size)
                val () = arabic_mark_classify(data, mcm, source, room, index, size)
            in
                walk(data, mcm, source, room, finish, count)
            end
        end
    end

implement arabic_mark_groups{c}(data, mcm, source, count) =
    arabic_mark_scratch_free(walk(data, mcm, source, ArabicMarkNoScratch(), 0, count))
