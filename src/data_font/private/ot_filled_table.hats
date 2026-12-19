(* The templates of ot_filled_table.sats. The including unit staloads mem.sats. *)
#ifndef ANTHRACITE_DATA_FONT_OT_FILLED_TABLE_HATS
#define ANTHRACITE_DATA_FONT_OT_FILLED_TABLE_HATS

#include "mem_array.hats"
staload "airlock.sats"
staload "data_font/private/ot_filled_table.sats"

implement{a} ot_filled_table_make{n}(count, zero) = let
    val rows = mem_array_make_elt<a>(g1int2uint_int_size(count), zero)
in
    OtFilledTable(rows, count, 0)
end

implement{a} ot_filled_table_count{n,i}(table) = let
    val+ OtFilledTable(rows, count, filled) = table
in
    count
end

implement{a} ot_filled_table_filled{n,i}(table) = let
    val+ OtFilledTable(rows, count, filled) = table
in
    filled
end

(* The next fill count is written as the room that is left less one, which has no upper bound to
   prove: filled < count, both naturals. *)
implement{a} ot_filled_table_append{n,i}(table, value) = let
    val+ ~OtFilledTable(rows, count, filled) = table
    val () = arrayptr_set_at<a>(rows, g1int2uint_int_size(filled), value)
in
    OtFilledTable(rows, count, arith_sub(count, arith_sub(arith_sub(count, filled), 1)))
end

implement{a} ot_filled_table_get{n,i}(table, index) = let
    val+ OtFilledTable(rows, count, filled) = table
in
    arrayptr_get_at<a>(rows, g1int2uint_int_size(index))
end

implement{a} ot_filled_table_dispose{n,i}(table) = let
    val+ ~OtFilledTable(rows, count, filled) = table
in
    mem_array_free<a>(rows, i2sz(count))
end

#endif
