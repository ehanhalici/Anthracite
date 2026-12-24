(* The modifiers a keyboard map names. Eight are real, one bit each (ModifierState); the others are virtual
   (LevelThree, NumLock, Alt), names a map gives to real ones. *)
staload "mem.sats"
staload "foundation/arith.sats"

(* The real modifiers of a set; beyond: it also has one that is none of the eight, which no state the program is
   told of can hold. *)
typedef Modifiers = @{
    real = ByteValue,
    beyond = bool
}

(* The virtual modifiers of a map: the name of each as where the text has it, and the real ones it stands for
   once something says which. *)
stadef VIRTUAL_MODIFIERS = 32

typedef VirtualSlot(m:int) = [a,l:nat | a + l <= m] @{
    at = int(a),
    size = int(l),
    told = bool,
    held = Modifiers
}

vtypedef VirtualModifiers(m:int) = [l:addr] arrayptr(VirtualSlot(m), l, VIRTUAL_MODIFIERS)

fun virtual_make{m:nat | m <= SZ_MAX}():<1> VirtualModifiers(m)
fun virtual_free{m:nat}(virtuals: VirtualModifiers(m)):<1> void

(* A virtual modifier of the map, or ~1. *)
typedef VirtualRead = [v:int | ~1 <= v; v < VIRTUAL_MODIFIERS] int(v)

(* The virtual modifier of that name, which has a place from now on; ~1 when a map has more of them than
   there can be. *)
fun virtual_named{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    virtuals: !VirtualModifiers(m),
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<!wrt> VirtualRead

(* It stands for these too. *)
fun virtual_stands{m:nat}(
    virtuals: !VirtualModifiers(m),
    v: VirtualRead,
    held: Modifiers
):<!wrt> void

(* The names of a virtual_modifiers statement, from after that word on: some with what they stand for (Hyper =
   0x4000). The place after them. *)
fun virtual_declared{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    virtuals: !VirtualModifiers(m),
    text: !BufN(m),
    i: int(i),
    e: int(e)
):<!wrt> [x:nat | i <= x; x <= e] int(x)

(* A set of modifiers from i on, names with + between them (none and all are names too), and the place
   after it. *)
typedef ModifiersRead(i:int,e:int) = [x:nat | i <= x; x <= e] @{
    held = Modifiers,
    next = int(x)
}

fun modifiers_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    virtuals: !VirtualModifiers(m),
    text: !BufN(m),
    i: int(i),
    e: int(e)
):<> ModifiersRead(i, e)
