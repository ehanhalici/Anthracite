#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/tables/ot_item_variation_types.sats"
staload "data_font/opentype/tables/ot_item_variation.sats"

fun round_fixed16(acc: llint): int = let
  val rounded = if acc >= 0LL then (acc + 32768LL) / 65536LL else (acc - 32768LL) / 65536LL
in airlock_i32(rounded) end

(* A column outside the file is SFNT_ABSENT16, which the sum turns into the malformed-row result. *)
fun column_delta(b: !Buf, s: OtSpan, rowAt: int, words: int, k: int): int =
  if ilt(k, words) then sfnt_signed16(b, iadd(s.offset, iadd(rowAt, imul(k, 2))))
  else let
    val raw = buf_peek(b, iadd(s.offset, iadd(rowAt, iadd(imul(words, 2), isub(k, words)))))
  in if ilt(raw, 0) then SFNT_ABSENT16 else if ige(raw, 128) then isub(raw, 256) else raw end

macdef ROW_MALFORMED = ~9223372036854775807LL

fun sum_delta_columns {n:nat} .<n>. (
  n: int(n), b: !Buf, s: OtSpan, regions: OtVariationRegionList, words: int,
  coords: !Buf, axisCount: int, rowAt: int, k: int, acc: llint
): llint =
  if n = 0 then acc else let
    val delta = column_delta(b, s, rowAt, words, k)
  in if ilt(delta, ~32768) then ROW_MALFORMED else let
    val rindex = ot_u16(b, s, iadd(6, imul(k, 2)))
    val sc = ot_item_var_region_scalar(b, regions, rindex, coords, axisCount)
    val term = g0int2int_int_llint(delta) * g0int2int_int_llint(sc)
    val nextAcc = acc + term
  in sum_delta_columns(n - 1, b, s, regions, words, coords, axisCount, rowAt, iadd(k, 1), nextAcc) end end

fun row_delta(total: llint): int =
  if total = ROW_MALFORMED then let
    val () = println!("event=item_var_delta status=rejected reason=row_malformed") in 0 end
  else round_fixed16(total)

implement ot_item_var_data_delta(
  b, s, regions, inner, coords, axisCount
) = let
  val itemCount = ot_u16(b, s, 0)
  val rawWords = ot_u16(b, s, 2)
  val words = imod(rawWords, WORD16_SIGN_BIT)
  val rcount = ot_u16(b, s, 4)
  val rowBytes = iadd(imul(words, 2), isub(rcount, words))
  val deltaOffset = iadd(6, imul(rcount, 2))
  val rowAt = iadd(deltaOffset, imul(inner, rowBytes))
in if ilt(inner, 0) orelse ige(inner, itemCount) orelse ilt(s.length, iadd(rowAt, rowBytes)) then 0
  else if rcount < 0 then let
    val () = println!("event=item_var_delta status=rejected reason=region_count_outside_file") in 0 end
  else row_delta(sum_delta_columns(rcount, b, s, regions, words, coords, axisCount, rowAt, 0, 0LL)) end
