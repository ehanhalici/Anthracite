staload "mem.sats"
staload "flag.sats"
staload "foundation/arith.sats"
staload "core_platform/input.sats"
staload "ui_workspace/commands/ui_cmd.sats"

macdef KEYMOD_CTRL = 1
macdef KEYMOD_ALT = 2
macdef KEYMOD_SHIFT = 4

macdef KEYCODE_LEFT = 257
macdef KEYCODE_RIGHT = 258
macdef KEYCODE_UP = 259
macdef KEYCODE_DOWN = 260
macdef KEYCODE_BACKSPACE = 261
macdef KEYCODE_DELETE = 262
macdef KEYCODE_HOME = 263
macdef KEYCODE_END = 264
macdef KEYCODE_RETURN = 265
macdef KEYCODE_TAB = 266
macdef KEYCODE_ESCAPE = 267
macdef KEYCODE_PAGE_UP = 268
macdef KEYCODE_PAGE_DOWN = 269
macdef KEYCODE_F1 = 272
macdef KEYCODE_F12 = 283
macdef KEYCODE_WHEEL_UP = 288
macdef KEYCODE_WHEEL_DOWN = 289

(* The keymap is a typed table: every entry holds a proven key sequence and its
   command, parsed once (keymap_parse_sequence, keybindings.json through
   config_load_keybindings); nothing reads a stored word back. *)
#define KEYMAP_MODS_MAX 7
#define KEYMAP_KEY_MAX 289
typedef KmMods = [m:nat | m <= KEYMAP_MODS_MAX] int(m)
typedef KmKey = [k:nat | k <= KEYMAP_KEY_MAX] int(k)

(* A key sequence: the chord (m1, k1), then the chord (m2, k2) when k2 > 0. *)
typedef KmSeq = @{
    m1 = KmMods,
    k1 = KmKey,
    m2 = KmMods,
    k2 = KmKey
}

(* The entries in binding order, at most KEYMAP_MAX. An unbound entry keeps its place with
   CMD_NONE (the settings list shows it as an empty row, as before). *)
#define KEYMAP_MAX 65536

datavtype KeymapOf(int) =
    | KmNil(0) of ()
    | {n:nat | n < KEYMAP_MAX} KmCons(n + 1) of (KmSeq, Cmd, KeymapOf(n))

vtypedef Keymap = [n:nat] KeymapOf(n)

fun keymap_seq
    {m1,k1,m2,k2:nat |
        m1 <= KEYMAP_MODS_MAX;
        k1 <= KEYMAP_KEY_MAX;
        m2 <= KEYMAP_MODS_MAX;
        k2 <= KEYMAP_KEY_MAX
    }
(m1: int(m1), k1: int(k1), m2: int(m2), k2: int(k2)):<> KmSeq
fun keymap_empty():<> Keymap
fun keymap_free(km: Keymap):<> void
fun keymap_count{n:nat}(km: !KeymapOf(n)):<> [n <= KEYMAP_MAX] int(n)
(* seq takes cmd: the entry holding it, else a new last entry. False when there is none and the
   table already holds KEYMAP_MAX entries: then nothing changes. *)
fun keymap_bind(km: &Keymap >> Keymap, seq: KmSeq, cmd: Cmd):<1> bool
fun keymap_unbind(km: &Keymap >> Keymap, seq: KmSeq):<1> void
(* km becomes the default table. *)
fun keymap_load_defaults(km: &Keymap >> Keymap):<1> void

(* The KEYMOD_* bits of the held modifiers, 0 to 7. *)
fun keymap_event_mods(m: Mods):<> [r:nat | r <= 7] int(r)
fun keymap_resolve(
    km: !Keymap,
    chord_active: &Toggle >> _,
    chord_mods: &KmMods >> _,
    chord_key: &KmKey >> _,
    mods: KmMods,
    key: KmKey,
    act: Toggle
):<1> Cmd
(* The command of one key press on its own, outside a chord; CMD_NONE for an unbound key. *)
fun keymap_key_cmd(km: !Keymap, k: !KeyPress):<1> Cmd
fun keymap_resolve_wheel(km: !Keymap, w: Pointer):<1> Cmd

fun keymap_cmd_name(cmd: Cmd):<> string
fun keymap_cmd_by_name{s,e:nat | s <= e; e <= SZ_MAX}(b: !Buf, st: int(s), en: int(e)):<1> Cmd
(* The key sequence written in src[st, en) ("Ctrl+S", "C-x C-s"), or None_vt for a text
   that names no key or a modifier outside the three. *)
fun keymap_parse_sequence{s,e:nat | s <= e; e <= SZ_MAX}(
    src: !Buf,
    st: int(s),
    en: int(e)
):<1> Option_vt(KmSeq)

fun keymap_format_chord(mods: KmMods, key: KmKey, dst: &Buf >> _):<1> void
(* Entry idx from 0; an index outside the table formats nothing. *)
fun keymap_format_entry(km: !Keymap, idx: Int, dst: &Buf >> _):<1> void
fun keymap_default_json(dst: &Buf >> _):<1> void
