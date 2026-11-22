#include "data_text/arabic/marks/arabic_marks_internal.hats"
implement arabic_mark_unit(source,index) = @{scalar=scalar_value(source,index),start=scalar_start(source,index),finish=scalar_end(source,index)}
implement arabic_mark_store(source,index,unit) = case+ source of
  | @ScalarText(values,starts,ends,count,errors) => let
      val ()=buf_set32(values,index,unit.scalar) and ()=buf_set32(starts,index,unit.start)
      val ()=buf_set32(ends,index,unit.finish) in fold@(source) end
fun initialize{p,n,i:nat | 4*(i+n) <= p} .<n>. (left: int(n),permutation: !BufN(p),index: int(i)): void =
  if left = 0 then () else let val ()=bufn_set32(permutation,index,index)
  in initialize(left-1,permutation,index+1) end
implement arabic_mark_initialize(permutation,count) = initialize(count,permutation,0)
