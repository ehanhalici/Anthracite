#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "core_platform/input.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/commands/ui_keymap.sats"
staload "ui_workspace/commands/ui_menu.sats"

(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

(* The numbers a caller names are parsed once, here: a negative one, or one past the largest
   buffer (SZ_MAX), names nothing (~1). *)
fn km_nat(x: int): [k:int | ~1 <= k; k <= SZ_MAX] int(k) = let
    val [k:int] k = airlock_int(x)
in
    if k >= 0 then
        (if k <= SZ_MAX_VALUE then k else ~1)
    else
        ~1
end

(* A start that lies in [0, e], or ~1. *)
fn km_start{e:nat}(e: int(e), x: int): [k:int | ~1 <= k; k <= e] int(k) = let
    val [k:int] k = airlock_int(x)
in
    if k >= 0 then (if k <= e then k else ~1) else ~1
end

(* A key code the keymap can hold, or ~1. *)
fn km_key(x: int): [k:int | ~1 <= k; k <= KEYMAP_KEY_MAX] int(k) = let
    val [k:int] k = airlock_int(x)
in
    if k >= 0 then
        (if k <= KEYMAP_KEY_MAX then k else ~1)
    else
        ~1
end

implement keymap_seq(m1, k1, m2, k2) = @{m1 = m1, k1 = k1, m2 = m2, k2 = k2}

implement keymap_empty() = KmNil()

fun km_free{n:nat} .<n>. (km: KeymapOf(n)): void =
    case+ km of
    | ~KmNil() => ()
    | ~KmCons(seq, cmd, rest) => km_free(rest)

implement keymap_free(km) = km_free(km)

fun km_is(e: KmSeq, m1: int, k1: int, m2: int, k2: int): bool =
    ieq(e.m1, m1) andalso ieq(e.k1, k1) andalso ieq(e.m2, m2) andalso ieq(e.k2, k2)

fun km_same(e: KmSeq, s: KmSeq): bool = km_is(e, s.m1, s.k1, s.m2, s.k2)

(* The first entry holding the single chord (m1, k1) loses its command. *)
fun km_clear_single{n:nat} .<n>. (km: &KeymapOf(n) >> KeymapOf(n), m1: int, k1: int): void =
    case+ km of
    | KmNil() => ()
    | @KmCons(e, cmd, rest) =>
        if km_is(e, m1, k1, 0, 0) then let
            val () = cmd := CMD_NONE
            prval () = fold@(km)
        in
            ()
        end else let
            val () = km_clear_single(rest, m1, k1)
            prval () = fold@(km)
        in
            ()
        end

(* Every two-chord entry starting with (m1, k1) loses its command. *)
fun km_clear_prefix{n:nat} .<n>. (km: &KeymapOf(n) >> KeymapOf(n), m1: int, k1: int): void =
    case+ km of
    | KmNil() => ()
    | @KmCons(e, cmd, rest) => let
            val () =
                if ieq(e.m1, m1) andalso ieq(e.k1, k1) andalso e.k2 > 0 then
                    cmd := CMD_NONE
                else
                    ()
            val () = km_clear_prefix(rest, m1, k1)
            prval () = fold@(km)
        in
            ()
        end

(* The first entry holding seq takes cmd; without one, a new last entry is added. *)
fun km_put{n:nat} .<n>. (km: &KeymapOf(n) >> KeymapOf(m), seq: KmSeq, code: Cmd): #[m:nat] void =
    case+ km of
    | ~KmNil() => km := KmCons(seq, code, KmNil())
    | @KmCons(e, cmd, rest) =>
        if km_same(e, seq) then let
            val () = cmd := code
            prval () = fold@(km)
        in
            ()
        end else let
            val () = km_put(rest, seq, code)
            prval () = fold@(km)
        in
            ()
        end

implement keymap_bind(km, seq, cmd) = let
    val () =
        if seq.k2 > 0 then
            km_clear_single(km, seq.m1, seq.k1)
        else
            km_clear_prefix(km, seq.m1, seq.k1)
in
    km_put(km, seq, cmd)
end

fun km_unbind{n:nat} .<n>. (km: &KeymapOf(n) >> KeymapOf(n), seq: KmSeq): void =
    case+ km of
    | KmNil() => ()
    | @KmCons(e, cmd, rest) =>
        if km_same(e, seq) then let
            val () = cmd := CMD_NONE
            prval () = fold@(km)
        in
            ()
        end else let
            val () = km_unbind(rest, seq)
            prval () = fold@(km)
        in
            ()
        end

implement keymap_unbind(km, seq) = km_unbind(km, seq)

implement keymap_event_mods(m) = let
    val c = m.ctrl
    val a = m.alt
    val s = m.shift
in
    (* the eight KEYMOD_CTRL (1) / KEYMOD_ALT (2) / KEYMOD_SHIFT (4) combinations *)
    if c then (
        if a then
            (if s then 7 else 3)
        else
            (if s then 5 else 1)
    ) else (
        if a then
            (if s then 6 else 2)
        else
            (if s then 4 else 0)
    )
end

fun km_lookup_cmd{n:nat} .<n>. (km: !KeymapOf(n), m1: int, k1: int, m2: int, k2: int): Cmd =
    case+ km of
    | KmNil() => CMD_NONE
    | KmCons(e, cmd, rest) =>
        if km_is(e, m1, k1, m2, k2) then
            cmd
        else
            km_lookup_cmd(rest, m1, k1, m2, k2)

fun km_has_prefix{n:nat} .<n>. (km: !KeymapOf(n), m1: int, k1: int): bool =
    case+ km of
    | KmNil() => false
    | KmCons(e, cmd, rest) =>
        if ieq(e.m1, m1) andalso ieq(e.k1, k1) andalso e.k2 > 0 andalso not(is_cmd(cmd, CMD_NONE))
        then
            true
        else
            km_has_prefix(rest, m1, k1)

fun km_resolve_second(
    km: !Keymap,
    ca: &Toggle >> _,
    cm: &int >> _,
    ck: &int >> _,
    mods: int,
    key: int
): Cmd = let
    val cancel =
        ieq(key, KEYCODE_ESCAPE) orelse (ine(anth_iand(mods, KEYMOD_CTRL), 0) andalso ieq(key, 103))
    val m1 = cm
    val k1 = ck
    val () = (ca := Off; cm := 0; ck := 0)
in
    if cancel then
        CMD_NONE
    else
        km_lookup_cmd(km, m1, k1, mods, key)
end

fun km_resolve_first(
    km: !Keymap,
    ca: &Toggle >> _,
    cm: &int >> _,
    ck: &int >> _,
    mods: int,
    key: int
): Cmd =
    if km_has_prefix(km, mods, key) then let
        val () = (ca := On; cm := mods; ck := key)
    in
        CMD_NONE
    end else let
        val matched = km_lookup_cmd(km, mods, key, 0, 0)
        val no_ca = ieq(anth_iand(mods, KEYMOD_CTRL + KEYMOD_ALT), 0)
    in
        if not(is_cmd(matched, CMD_NONE)) then
            matched
        else if no_ca andalso ilt(key, 256) then
            CMD_TEXT_INPUT
        else
            CMD_NONE
    end

implement keymap_resolve(km, ca, cm, ck, mods, key, act) =
    if is_off(act) then let
        val () = (ca := Off; cm := 0; ck := 0)
    in
        if ieq(key, KEYCODE_ESCAPE) then
            CMD_ESCAPE
        else
            CMD_NONE
    end else if is_on(ca) then
        km_resolve_second(km, ca, cm, ck, mods, key)
    else
        km_resolve_first(km, ca, cm, ck, mods, key)

implement keymap_resolve_wheel(km, w) = let
    val mods = keymap_event_mods(w.mods)
    val key =
        if is_btn(w.btn, BtnWheelUp) then
            KEYCODE_WHEEL_UP
        else
            KEYCODE_WHEEL_DOWN
in
    km_lookup_cmd(km, mods, key, 0, 0)
end

#include "ui_workspace/commands/private/ui_keymap/keymap_names.hats"
#include "ui_workspace/commands/private/ui_keymap/keymap_parse.hats"
#include "ui_workspace/commands/private/ui_keymap/keymap_defaults.hats"

fun km_format_seq(e: KmSeq, cmd: Cmd, dst: &Buf >> _): void =
    if not(is_cmd(cmd, CMD_NONE)) then (
        keymap_format_chord(e.m1, e.k1, dst);
        if e.k2 > 0 then (
            buffer_append_string(dst, " ");
            keymap_format_chord(e.m2, e.k2, dst)
        ) else
            ();
        buffer_append_string(dst, " -> ");
        buffer_append_string(dst, keymap_cmd_name(cmd))
    ) else
        ()

(* Entry idx counted from the first; an index outside the table formats nothing. *)
fun km_format_nth{n:nat}{i:int | ~1 <= i} .<n>. (
    km: !KeymapOf(n),
    idx: int(i),
    dst: &Buf >> _
): void =
    case+ km of
    | KmNil() => ()
    | KmCons(e, cmd, rest) =>
        if idx < 0 then
            ()
        else if idx = 0 then
            km_format_seq(e, cmd, dst)
        else
            km_format_nth(rest, idx - 1, dst)

implement keymap_format_entry(km, idx, dst) = let
    val () = buffer_clear(dst)
in
    km_format_nth(km, km_nat(idx), dst)
end
