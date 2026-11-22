#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_status.sats"

(* invariant: pops never cross the base entry (callers test depth first) *)
fun status_invalid(): void = anth_die_void()
(* invariant: override codes are written only by override_code *)
fun override_invalid(): BidiOverride = anth_die_box()
fun entry_invalid(): BidiEntry = anth_die_box()

fun override_code(value: BidiOverride): int = case+ value of
  | OverrideNone() => 0 | OverrideLeft() => 1 | OverrideRight() => 2
fun override_of(value: int): BidiOverride = case+ value of
  | 0 => OverrideNone() | 1 => OverrideLeft() | 2 => OverrideRight() | _ => override_invalid()
fun entry_code(entry: BidiEntry): int = case+ entry of
  | EmbeddingEntry() => 0 | IsolateEntry() => 1
fun entry_of(value: int): BidiEntry = case+ value of
  | 0 => EmbeddingEntry() | 1 => IsolateEntry() | _ => entry_invalid()

(* Fixed capacity 127: the base level sits at the proven slot 0. *)
implement bidi_status_make(base) = let
  val levels = bufn_make(BIDI_STATUS_CAPACITY)
  val () = bufn_set(levels,0,base)
in BidiStatus(levels,bufn_make(BIDI_STATUS_CAPACITY),bufn_make(BIDI_STATUS_CAPACITY),1) end

implement bidi_status_level(status) = let
  val+ BidiStatus(levels,overrides,isolates,n) = status
in bufn_get(levels,n-1) end
implement bidi_status_override(status) = let
  val+ BidiStatus(levels,overrides,isolates,n) = status
in override_of(bufn_get(overrides,n-1)) end
implement bidi_status_isolate(status) = let
  val+ BidiStatus(levels,overrides,isolates,n) = status
in case+ entry_of(bufn_get(isolates,n-1)) of | IsolateEntry() => true | EmbeddingEntry() => false end
implement bidi_status_depth(status) = let val+ BidiStatus(levels,overrides,isolates,n) = status in n end

fun write_entry{d:nat | d < BIDI_STATUS_SLOTS}(
  levels: !BufN(BIDI_STATUS_SLOTS), overrides: !BufN(BIDI_STATUS_SLOTS), isolates: !BufN(BIDI_STATUS_SLOTS),
  n: int(d), level: int, override: BidiOverride, entry: BidiEntry): void = let
  val () = bufn_set(levels,n,level)
  val () = bufn_set(overrides,n,override_code(override))
in bufn_set(isolates,n,entry_code(entry)) end

implement bidi_status_push(status,level,override,entry) = case+ status of
  | @BidiStatus(levels,overrides,isolates,n) => let
      val () = if ilt(level,0) orelse igt(level,BIDI_MAX_DEPTH) then status_invalid() else ()
    in if n < BIDI_STATUS_CAPACITY then let
        val () = write_entry(levels,overrides,isolates,n,level,override,entry)
        val () = n := n+1
      in fold@(status) end
      else let val () = status_invalid() in fold@(status) end end

implement bidi_status_pop(status) = case+ status of
  | @BidiStatus(levels,overrides,isolates,n) =>
      if n >= 2 then let val () = n := n-1 in fold@(status) end
      else let val () = status_invalid() in fold@(status) end

implement bidi_new_level(status,direction) = let val level = bidi_status_level(status) in
  case+ direction of
  | EmbedLeft() => iadd(level,isub(2,imod(level,2)))
  | EmbedRight() => iadd(level,iadd(1,imod(level,2))) end

implement bidi_override_class(status,original) = case+ bidi_status_override(status) of
  | OverrideNone() => original | OverrideLeft() => BL() | OverrideRight() => BR()

implement bidi_status_dispose(status) = let
  val+ ~BidiStatus(levels,overrides,isolates,n) = status
  val () = bufn_free(levels)
  val () = bufn_free(overrides)
in bufn_free(isolates) end
