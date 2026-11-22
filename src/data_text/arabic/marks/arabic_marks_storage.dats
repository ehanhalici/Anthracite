#include "data_text/arabic/marks/arabic_marks_internal.hats"
(* One check per column that the word at index lies in the capacity; the write is then proven. *)
fun put_word{c:nat}(b: !BufN(c),index: int,value: int): bool = let
  val k = airlock_int(index)
in if k >= 0 then (if bufn_capacity(b) >= 4*k+4 then let val ()=bufn_set32(b,k,value) in true end else false) else false end
fun put_column(b: &Buf >> Buf,index: int,value: int): bool = let
  val ()=buf_index_var(b)
  val stored=put_word(b,index,value)
  val ()=buf_unindex_var(b)
in stored end
implement arabic_mark_unit(source,index) = @{scalar=scalar_value(source,index),start=scalar_start(source,index),finish=scalar_end(source,index)}
implement arabic_mark_store(source,index,unit) = case+ source of
  | @ScalarText(values,starts,ends,count,errors) => let
      val a=put_column(values,index,unit.scalar)
      val b=if a then put_column(starts,index,unit.start) else false
      val c=if b then put_column(ends,index,unit.finish) else false
    in let prval ()=fold@(source) in c end end
fun initialize{p,n,i:nat | 4*(i+n) <= p} .<n>. (left: int(n),permutation: !BufN(p),index: int(i)): void =
  if left = 0 then () else let val ()=bufn_set32(permutation,index,index)
  in initialize(left-1,permutation,index+1) end
implement arabic_mark_initialize(permutation,count) = initialize(count,permutation,0)
