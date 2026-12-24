#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "os_win/base/machine_records.sats"

(* SYSTEM_LOGICAL_PROCESSOR_INFORMATION_EX: what a record is of, how many bytes it has, and then a
   PROCESSOR_RELATIONSHIP or a CACHE_RELATIONSHIP. *)
macdef RECORD_SIZE = 4
macdef RECORD_HEAD = 8
macdef OF_CORE = 0
macdef OF_CACHE = 2
macdef CORE_GROUP_COUNT = 30
macdef CORE_GROUPS = 32
macdef CACHE_LEVEL = 8
macdef CACHE_BYTES = 12
macdef CACHE_KIND = 16
macdef CACHE_GROUP_COUNT = 38
macdef CACHE_GROUPS = 40
(* The kind of a cache of instructions alone. *)
macdef KIND_INSTRUCTIONS = 1
(* GROUP_AFFINITY: the mask, 8 bytes, and the group behind it. *)
macdef GROUP_BYTES = 16
macdef GROUP_NUMBER = 8

fn byte_at{o:nat | o < MACHINE_BYTES}(bytes: &MachineBytes, o: int(o)):<> ByteValue =
    byte_nat(bytes.[o])

fn half_at{o:nat | o + 2 <= MACHINE_BYTES}(bytes: &MachineBytes, o: int(o)):<> natLt(65536) =
    byte_at(bytes, o) + 256 * byte_at(bytes, o + 1)

(* ~1 for a word from 2^31 on. *)
fn word_at{o:nat | o + 4 <= MACHINE_BYTES}(
    bytes: &MachineBytes,
    o: int(o)
):<> [r:int | ~1 <= r; r <= I32_MAX] int(r) = let
    val low = half_at(bytes, o)
    val high = half_at(bytes, o + 2)
in
    if high < 32768 then low + 65536 * high else ~1
end

fn quarter_at{o:nat | o + 2 <= MACHINE_BYTES}(bytes: &MachineBytes, o: int(o)):<> ullint =
    g0int2uint_int_ullint(half_at(bytes, o))

fn mask_at{o:nat | o + 8 <= MACHINE_BYTES}(bytes: &MachineBytes, o: int(o)):<> ProcessorMask =
    g0uint_lor_ullint(
        g0uint_lor_ullint(quarter_at(bytes, o), g0uint_lsl_ullint(quarter_at(bytes, o + 2), 16)),
        g0uint_lor_ullint(
            g0uint_lsl_ullint(quarter_at(bytes, o + 4), 32),
            g0uint_lsl_ullint(quarter_at(bytes, o + 6), 48)
        )
    )

(* ---- Records --------------------------------------------------------------------------------- *)

(* The bytes of the record at o; 0 when it does not lie before t. *)
fn record_bytes{t:nat | t <= MACHINE_BYTES}{o:nat | o < t}(
    bytes: &MachineBytes,
    t: int(t),
    o: int(o)
):<> [z:nat | z == 0 || (z >= 8 && o + z <= t)] int(z) =
    if t - o < RECORD_HEAD then
        0
    else let
        val z = word_at(bytes, o + RECORD_SIZE)
    in
        if z < RECORD_HEAD then
            0
        else if z <= t - o then
            z
        else
            0
    end

implement record_behind(bytes, t, o) = let
    val z = record_bytes(bytes, t, o)
in
    if z = 0 then t else o + z
end

(* The masks of the group among those from g to e, together. *)
fun masks_from{g,e:nat | g <= e; e <= MACHINE_BYTES} .<e-g>. (
    bytes: &MachineBytes,
    g: int(g),
    e: int(e),
    left: Nat,
    group: ProcessorGroup,
    found: ProcessorMask
):<> ProcessorMask =
    if left = 0 then
        found
    else if g + GROUP_BYTES > e then
        found
    else let
        val same = half_at(bytes, g + GROUP_NUMBER) = group
        val found = (
            if same then
                g0uint_lor_ullint(found, mask_at(bytes, g))
            else
                found
        ): ullint
    in
        masks_from(bytes, g + GROUP_BYTES, e, left - 1, group, found)
    end

implement core_mask(bytes, t, o, group) = let
    val z = record_bytes(bytes, t, o)
in
    if z < CORE_GROUPS then
        0ULL
    else if word_at(bytes, o) <> OF_CORE then
        0ULL
    else let
        val count = half_at(bytes, o + CORE_GROUP_COUNT)
    in
        masks_from(bytes, o + CORE_GROUPS, o + z, count, group, 0ULL)
    end
end

(* A system before Windows 11 leaves the count of a cache's groups 0: there is one. *)
fn cache_mask{t:nat | t <= MACHINE_BYTES}{o:nat | o < t}(
    bytes: &MachineBytes,
    t: int(t),
    o: int(o),
    level: CacheLevel,
    group: ProcessorGroup
):<> CacheFound = let
    val z = record_bytes(bytes, t, o)
in
    if z < CACHE_GROUPS then
        @{mask = 0ULL, bytes = 0}
    else if word_at(bytes, o) <> OF_CACHE then
        @{mask = 0ULL, bytes = 0}
    else if byte_at(bytes, o + CACHE_LEVEL) <> level then
        @{mask = 0ULL, bytes = 0}
    else if word_at(bytes, o + CACHE_KIND) = KIND_INSTRUCTIONS then
        @{mask = 0ULL, bytes = 0}
    else let
        val count = half_at(bytes, o + CACHE_GROUP_COUNT)
        val count = (if count = 0 then 1 else count): Nat
        val size = word_at(bytes, o + CACHE_BYTES)
        val size = (if size < 0 then 2147483647 else size): Nat
        val mask = masks_from(bytes, o + CACHE_GROUPS, o + z, count, group, 0ULL)
    in
        @{mask = mask, bytes = size}
    end
end

(* ---- Walks -------------------------------------------------------------------------------------- *)

fun core_from{t:nat | t <= MACHINE_BYTES}{o:nat | o <= t} .<t-o>. (
    bytes: &MachineBytes,
    t: int(t),
    o: int(o),
    group: ProcessorGroup
):<> RecordAt(t) =
    if o >= t then
        ~1
    else if core_mask(bytes, t, o, group) <> 0ULL then
        o
    else
        core_from(bytes, t, record_behind(bytes, t, o), group)

implement next_core(bytes, t, o, group) = core_from(bytes, t, o, group)

fun cache_from{t:nat | t <= MACHINE_BYTES}{o:nat | o <= t} .<t-o>. (
    bytes: &MachineBytes,
    t: int(t),
    o: int(o),
    level: CacheLevel,
    group: ProcessorGroup,
    mask: ProcessorMask
):<> CacheFound =
    if o >= t then
        @{mask = 0ULL, bytes = 0}
    else let
        val cache = cache_mask(bytes, t, o, level, group)
    in
        if g0uint_land_ullint(cache.mask, mask) <> 0ULL then
            cache
        else
            cache_from(bytes, t, record_behind(bytes, t, o), level, group, mask)
    end

implement cache_of(bytes, t, level, group, mask) = cache_from(bytes, t, 0, level, group, mask)

fun cores_from{t:nat | t <= MACHINE_BYTES}{o:nat | o <= t}{n:nat | n <= o} .<t-o>. (
    bytes: &MachineBytes,
    t: int(t),
    o: int(o),
    group: ProcessorGroup,
    mask: ProcessorMask,
    n: int(n)
):<> Nat =
    if o >= t then
        n
    else let
        val here = g0uint_land_ullint(core_mask(bytes, t, o, group), mask) <> 0ULL
        val next = record_behind(bytes, t, o)
    in
        if here then
            cores_from(bytes, t, next, group, mask, n + 1)
        else
            cores_from(bytes, t, next, group, mask, n)
    end

implement cores_behind(bytes, t, group, mask) = cores_from(bytes, t, 0, group, mask, 0)
