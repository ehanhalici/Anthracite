#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/fs.sats"
staload "core_platform/x11.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/commands/ui_keymap.sats"
staload "ui_workspace/commands/ui_menu.sats"

fun anth_ior(a: int, b: int): int =
  isub(iadd(a, b), anth_iand(a, b))

(* The table holds n whole entries of KEYMAP_ENTRY_WORDS = 6 words (24 bytes): n is the length
   in entries, a static bound below the capacity, so entry i < n and its words f < 6 are proven. *)
fun km_entries{c:nat}(km: !BufN(c)): [n:nat | 24*n <= c] int(n) = ndiv_g1int_int1(bufn_len(km),24)
fun km_word{c,i,f:nat | 24*(i+1) <= c; f < 6}(km: !BufN(c), i: int(i), f: int(f)): int = bufn_get32(km, 6*i+f)
fun km_set_word{c,i,f:nat | 24*(i+1) <= c; f < 6}(km: !BufN(c), i: int(i), f: int(f), v: int): void = bufn_set32(km, 6*i+f, v)

implement keymap_count(km) = let
  val n = airlock_int(buf_len(km))
in
  if n >= 0 then ndiv_g1int_int1(n, 24) else let
    val () = println! ("event=keymap_count status=rejected reason=negative_length value=", n)
  in 0 end
end
implement keymap_clear(km) = buf_clear(km)

fun km_same_seq{c,i:nat | 24*(i+1) <= c}(km: !BufN(c), i: int(i), m1: int, k1: int, m2: int, k2: int): bool =
  ieq(km_word(km, i, 0), m1)
  andalso ieq(km_word(km, i, 1), k1)
  andalso ieq(km_word(km, i, 2), m2)
  andalso ieq(km_word(km, i, 3), k2)

(* The first entry i..n-1 holding the sequence, or ~1. *)
fun km_find_m{c,n,i:nat | i <= n; 24*n <= c} .<n-i>. (
  km: !BufN(c), n: int(n), i: int(i), m1: int, k1: int, m2: int, k2: int
): [r:int | r >= ~1; r < n] int(r) =
  if i >= n then ~1
  else if km_same_seq(km, i, m1, k1, m2, k2) then i
  else km_find_m(km, n, i+1, m1, k1, m2, k2)

fun km_has_prefix_m{c,n,i:nat | i <= n; 24*n <= c} .<n-i>. (km: !BufN(c), n: int(n), i: int(i), m1: int, k1: int): bool =
  if i >= n then false
  else let
    val em1 = km_word(km, i, KEYMAP_FLD_MOD1)
    val ek1 = km_word(km, i, KEYMAP_FLD_KEY1)
    val ek2 = km_word(km, i, KEYMAP_FLD_KEY2)
    val ecmd = km_word(km, i, KEYMAP_FLD_CMD)
  in
    if ieq(em1, m1) andalso ieq(ek1, k1) andalso igt(ek2, 0) andalso igt(ecmd, 0) then true
    else km_has_prefix_m(km, n, i+1, m1, k1)
  end

fun km_clear_single_conflict{c,n:nat | 24*n <= c}(km: !BufN(c), n: int(n), m1: int, k1: int): void = let
  val idx = km_find_m(km, n, 0, m1, k1, 0, 0)
in
  if idx >= 0 then km_set_word(km, idx, KEYMAP_FLD_CMD, 0) else ()
end

fun km_clear_prefix_conflicts_m{c,n,i:nat | i <= n; 24*n <= c} .<n-i>. (
  km: !BufN(c), n: int(n), i: int(i), m1: int, k1: int
): void =
  if i >= n then ()
  else let
    val em1 = km_word(km, i, KEYMAP_FLD_MOD1)
    val ek1 = km_word(km, i, KEYMAP_FLD_KEY1)
    val ek2 = km_word(km, i, KEYMAP_FLD_KEY2)
    val () = if ieq(em1, m1) andalso ieq(ek1, k1) andalso igt(ek2, 0) then
      km_set_word(km, i, KEYMAP_FLD_CMD, 0) else ()
  in
    km_clear_prefix_conflicts_m(km, n, i+1, m1, k1)
  end

fun km_write_slot{c,i:nat | 24*(i+1) <= c}(km: !BufN(c), i: int(i), m1: int, k1: int, m2: int, k2: int, code: int): void = let
  val () = km_set_word(km, i, KEYMAP_FLD_MOD1, m1)
  val () = km_set_word(km, i, KEYMAP_FLD_KEY1, k1)
  val () = km_set_word(km, i, KEYMAP_FLD_MOD2, m2)
  val () = km_set_word(km, i, KEYMAP_FLD_KEY2, k2)
  val () = km_set_word(km, i, KEYMAP_FLD_CMD, code)
in
  km_set_word(km, i, KEYMAP_FLD_ARG, 0)
end

(* Rebinding grows the table by one entry first (a no-op for the capacity when it already
   holds the entry), then either rewrites the entry found or fills the new last one. *)
fun km_bind_in{c:nat}(km: &BufN(c) >> BufN(c2), m1: int, k1: int, m2: int, k2: int, code: int): #[c2:nat] void = let
  val n = km_entries(km)
  val () = if igt(k2, 0) then km_clear_single_conflict(km, n, m1, k1)
           else km_clear_prefix_conflicts_m(km, n, 0, m1, k1)
  val existing = km_find_m(km, n, 0, m1, k1, m2, k2)
  val () = bufn_reserve(km, 24*(n+1))
in
  if existing >= 0 then km_write_slot(km, existing, m1, k1, m2, k2, code)
  else let
    val () = bufn_set_len(km, 24*(n+1))
  in km_write_slot(km, n, m1, k1, m2, k2, code) end
end

implement keymap_bind(km, m1, k1, m2, k2, cmd) = let
  val () = buf_index_var(km)
  val () = km_bind_in(km, m1, k1, m2, k2, cmd_code(cmd))
in buf_unindex_var(km) end

fun km_unbind_in{c:nat}(km: !BufN(c), m1: int, k1: int, m2: int, k2: int): void = let
  val n = km_entries(km)
  val idx = km_find_m(km, n, 0, m1, k1, m2, k2)
in
  if idx >= 0 then km_set_word(km, idx, KEYMAP_FLD_CMD, 0) else ()
end

implement keymap_unbind(km, m1, k1, m2, k2) = let
  val () = buf_index_var(km)
  val () = km_unbind_in(km, m1, k1, m2, k2)
in buf_unindex_var(km) end

implement keymap_event_mods(ev) = let
  val c = ctrl_on(ev)
  val a = alt_on(ev)
  val s = shift_on(ev)
in
  (* the eight KEYMOD_CTRL (1) / KEYMOD_ALT (2) / KEYMOD_SHIFT (4) combinations *)
  if c then (if a then (if s then 7 else 3) else (if s then 5 else 1))
  else (if a then (if s then 6 else 2) else (if s then 4 else 0))
end

(* The C side returns printable ASCII, a KEYCODE_* value or 0; any other value is rejected visibly and reads as no key. *)
implement keymap_event_key(ev) = let
  val k = airlock_int(ev_keysym(ev))
in
  if k >= 0 then (
    if k <= 283 then k else let
      val () = println! ("event=keymap_event_key status=rejected reason=out_of_range value=", k)
    in 0 end
  ) else let
    val () = println! ("event=keymap_event_key status=rejected reason=negative value=", k)
  in 0 end
end

fun km_lookup_cmd{c:nat}(km: !BufN(c), m1: int, k1: int, m2: int, k2: int): Cmd = let
  val n = km_entries(km)
  val idx = km_find_m(km, n, 0, m1, k1, m2, k2)
in
  if idx >= 0 then cmd_of_code(km_word(km, idx, KEYMAP_FLD_CMD)) else CMD_NONE
end

fun km_has_prefix{c:nat}(km: !BufN(c), m1: int, k1: int): bool = km_has_prefix_m(km, km_entries(km), 0, m1, k1)

fun km_resolve_second{c:nat}(
  km: !BufN(c), ca: &Toggle >> _, cm: &int >> _, ck: &int >> _, mods: int, key: int
): Cmd = let
  val cancel = ieq(key, KEYCODE_ESCAPE) orelse (ine(anth_iand(mods, KEYMOD_CTRL), 0) andalso ieq(key, 103))
  val m1 = cm
  val k1 = ck
  val () = (ca := Off; cm := 0; ck := 0)
in
  if cancel then CMD_NONE else km_lookup_cmd(km, m1, k1, mods, key)
end

fun km_resolve_first{c:nat}(
  km: !BufN(c), ca: &Toggle >> _, cm: &int >> _, ck: &int >> _, mods: int, key: int
): Cmd =
  if km_has_prefix(km, mods, key) then let
    val () = (ca := On; cm := mods; ck := key)
  in
    CMD_NONE
  end else let
    val matched = km_lookup_cmd(km, mods, key, 0, 0)
    val no_ca = ieq(anth_iand(mods, iadd(KEYMOD_CTRL, KEYMOD_ALT)), 0)
  in
    if not(is_cmd(matched, CMD_NONE)) then matched
    else if no_ca andalso ilt(key, 256) then CMD_TEXT_INPUT
    else CMD_NONE
  end

fun km_resolve_in{c:nat}(km: !BufN(c), ca: &Toggle >> _, cm: &int >> _, ck: &int >> _, mods: int, key: int, act: Toggle): Cmd =
  if is_off(act) then let
    val () = (ca := Off; cm := 0; ck := 0)
  in
    if ieq(key, KEYCODE_ESCAPE) then CMD_ESCAPE else CMD_NONE
  end else if is_on(ca) then km_resolve_second(km, ca, cm, ck, mods, key)
  else km_resolve_first(km, ca, cm, ck, mods, key)

implement keymap_resolve(km, ca, cm, ck, mods, key, act) = let
  val () = buf_index_var(km)
  val cmd = km_resolve_in(km, ca, cm, ck, mods, key, act)
  val () = buf_unindex_var(km)
in cmd end

fun km_wheel_in{c:nat}(km: !BufN(c), mods: int, key: int): Cmd = km_lookup_cmd(km, mods, key, 0, 0)

implement keymap_resolve_wheel(km, ev) = let
  val mods = keymap_event_mods(ev)
  val key = if is_btn(button_of(ev_button(ev)), BtnWheelUp) then KEYCODE_WHEEL_UP else KEYCODE_WHEEL_DOWN
  val () = buf_index_var(km)
  val cmd = km_wheel_in(km, mods, key)
  val () = buf_unindex_var(km)
in cmd end

#include "ui_workspace/commands/private/ui_keymap/keymap_names.hats"
#include "ui_workspace/commands/private/ui_keymap/keymap_parse.hats"
#include "ui_workspace/commands/private/ui_keymap/keymap_defaults.hats"

(* Entry idx of n, parsed once against the entry count (an index outside it formats nothing). *)
fun km_format_in{c:nat}(km: !BufN(c), idx: int, dst: &Buf >> _): void = let
  val n = km_entries(km)
  val i = airlock_int(idx)
in
  if i >= 0 then (if i < n then let
    val ccode = km_word(km, i, KEYMAP_FLD_CMD)
    val cmd = cmd_of_code(ccode)
    val k2 = km_word(km, i, KEYMAP_FLD_KEY2)
  in
    if igt(ccode, 0) then (
      keymap_format_chord(km_word(km, i, KEYMAP_FLD_MOD1), km_word(km, i, KEYMAP_FLD_KEY1), dst);
      if igt(k2, 0) then (buffer_append_string(dst, " "); keymap_format_chord(km_word(km, i, KEYMAP_FLD_MOD2), k2, dst)) else ();
      buffer_append_string(dst, " -> ");
      buffer_append_string(dst, keymap_cmd_name(cmd))
    ) else ()
  end else ()) else ()
end

implement keymap_format_entry(km, idx, dst) = let
  val () = buffer_clear(dst)
  val () = buf_index_var(km)
  val () = km_format_in(km, idx, dst)
in buf_unindex_var(km) end
