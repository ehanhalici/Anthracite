#include "data_text/arabic/marks/arabic_marks_internal.hats"
#include "data_text/unicode/buf_view.hats"
implement arabic_mark_unit(source,index) = @{scalar=scalar_value(source,index),start=scalar_start(source,index),finish=scalar_end(source,index)}
implement arabic_mark_store(source,index,unit) = case+ source of
  | @ScalarText(values,starts,ends,count,errors) => let
      val ()=field_set32(values,index,unit.scalar) and ()=field_set32(starts,index,unit.start)
      val ()=field_set32(ends,index,unit.finish) in fold@(source) end
fun initialize{p:nat}{n:nat} .<n>. (left: int(n),permutation: !BufN(p),index: int): void =
  if left = 0 then () else let val ()=bv_set32(permutation,index,index)
  in initialize(left-1,permutation,iadd(index,1)) end
implement arabic_mark_initialize(permutation,count) = initialize(airlock_nat(count),permutation,0)
