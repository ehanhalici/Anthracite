#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_order.sats"

(* invariant: class counters index within the 256-entry counter buffer *)
fun bucket_invalid(): void = anth_die_void()

fun counters_clear{i:nat | i <= 256} .<256-i>. (counters: !BufN(1024), i: int(i)): void =
  if i >= 256 then () else let val () = bufn_set32(counters,i,0) in counters_clear(counters,i+1) end

(* A class byte is a value in 0..255; it selects its counter word. *)
fun frequencies{c,s,z,i:nat | s+z <= c; i <= z} .<z-i>. (
  classes: !BufN(c), counters: !BufN(1024), s: int(s), z: int(z), i: int(i)
): void = if i >= z then () else let
  val ccc = airlock_int(bufn_get(classes,s+i))
in if ccc >= 0 then (if ccc < 256 then let
      val () = bufn_set32(counters,ccc,iadd(bufn_get32(counters,ccc),1))
    in frequencies(classes,counters,s,z,i+1) end else bucket_invalid()) else bucket_invalid() end

fun prefixes{i:nat | i <= 256} .<256-i>. (counters: !BufN(1024), i: int(i), total: int): void =
  if i >= 256 then () else let
    val count = bufn_get32(counters,i)
    val () = bufn_set32(counters,i,total)
  in prefixes(counters,i+1,iadd(total,count)) end

(* The counting-sort target is a value in [0, z): it selects a permutation word. *)
fun scatter{c,p,s,z,i:nat | s+z <= c; 4*z <= p; i <= z} .<z-i>. (
  classes: !BufN(c), permutation: !BufN(p), counters: !BufN(1024), s: int(s), z: int(z), i: int(i)
): void = if i >= z then () else let
  val ccc = airlock_int(bufn_get(classes,s+i))
in if ccc >= 0 then (if ccc < 256 then let
      val target = airlock_int(bufn_get32(counters,ccc))
    in if target >= 0 then (if target < z then let
          val () = bufn_set32(permutation,target,i)
          val () = bufn_set32(counters,ccc,target+1)
        in scatter(classes,permutation,counters,s,z,i+1) end else bucket_invalid()) else bucket_invalid() end
    else bucket_invalid()) else bucket_invalid() end

implement normalization_order_segment(cols,classes,permutation,counters,s,z) = let
  val () = counters_clear(counters,0)
  val () = frequencies(classes,counters,s,z,0)
  val () = prefixes(counters,0,0)
  val () = scatter(classes,permutation,counters,s,z,0)
in normalization_order_permute(cols,classes,permutation,s,z) end
