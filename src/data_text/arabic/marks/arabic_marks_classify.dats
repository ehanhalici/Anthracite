#include "data_text/arabic/marks/arabic_marks_internal.hats"
#include "data_text/unicode/buf_view.hats"
fun classify{r,n:nat} .<n>. (left: int(n),data: !NormalizationData,mcm: !PropertyMap(9),source: !ScalarText,
  roles: !BufN(r),counts: !ArabicRoleCounts,index: int,state: ArabicMarkState): void =
  if left = 0 then () else let
    val cp=scalar_value(source,index) val info=normalization_info(data,cp)
    val step=arabic_mark_step(state,info.ccc,ieq(property_value(mcm,cp),1))
    val role=arabic_mark_role_code(step.role)
    val at=airlock_below(role,4)
    val ()=bv_set(roles,index,role) and ()=bufn_set32(counts,at,iadd(bufn_get32(counts,at),1))
  in classify(left-1,data,mcm,source,roles,counts,iadd(index,1),step.state) end
fun zero_counts{i:nat | i <= 4} .<4-i>. (counts: !ArabicRoleCounts,index: int(i)): void =
  if index < 4 then let val ()=bufn_set32(counts,index,0) in zero_counts(counts,index+1) end else ()
fun offsets{n:nat}{i:nat | i+n <= 4} .<n>. (left: int(n),counts: !ArabicRoleCounts,index: int(i),offset: int): void =
  if left = 0 then () else let val count=bufn_get32(counts,index) val ()=bufn_set32(counts,index,offset)
  in offsets(left-1,counts,index+1,iadd(offset,count)) end
fun scatter{r,p:nat}{n:nat} .<n>. (left: int(n),roles: !BufN(r),permutation: !BufN(p),counts: !ArabicRoleCounts,index: int): void =
  if left = 0 then () else let val role=airlock_below(bv_get(roles,index),4) val position=bufn_get32(counts,role)
    val ()=bv_set32(permutation,index,position) and ()=bufn_set32(counts,role,iadd(position,1))
  in scatter(left-1,roles,permutation,counts,iadd(index,1)) end
implement arabic_mark_classify(data,mcm,source,roles,permutation,counts,start,finish) = let
  val count=airlock_nat(isub(finish,start)) val ()=zero_counts(counts,0)
  val ()=classify(count,data,mcm,source,roles,counts,start,@{ccc=0,gate=MarkPrefixOpen()})
  val ()=offsets(4,counts,0,start)
in scatter(count,roles,permutation,counts,start) end
