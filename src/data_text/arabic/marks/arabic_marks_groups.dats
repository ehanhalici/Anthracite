#include "data_text/arabic/marks/arabic_marks_internal.hats"
fun end_of{c,i:nat | i <= c} .<c-i>. (count: int(c),data: !NormalizationData,source: !ScalarText,index: int(i)): [j:int | i <= j; j <= c] int(j) =
  if index >= count then index else let
    val info=normalization_info(data,scalar_value(source,index))
  in if ieq(info.ccc,0) then index else end_of(count,data,source,index+1) end
fun walk{r,p,c,i:nat | i <= c} .<c-i>. (data: !NormalizationData,mcm: !PropertyMap(9),source: !ScalarText,
  roles: !BufN(r),permutation: !BufN(p),counts: !ArabicRoleCounts,index: int(i),count: int(c)): void =
  if index >= count then () else let
    val info=normalization_info(data,scalar_value(source,index))
  in if ieq(info.ccc,0) then walk(data,mcm,source,roles,permutation,counts,index+1,count) else let
      val finish=end_of(count,data,source,index+1)
      val ()=arabic_mark_classify(data,mcm,source,roles,permutation,counts,index,finish)
    in walk(data,mcm,source,roles,permutation,counts,finish,count) end end
implement arabic_mark_groups(data,mcm,source,roles,permutation,counts) =
  walk(data,mcm,source,roles,permutation,counts,0,airlock_nat(scalar_count(source)))
