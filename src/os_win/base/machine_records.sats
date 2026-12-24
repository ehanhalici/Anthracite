(* What GetLogicalProcessorInformationEx fills a room with: a record for each core and each cache, one behind another,
   with the logical processors it has as the bits of a mask in each group of them. Nothing the bytes say is
   believed: a record that does not lie in them ends the walk. Pure: no call is made. *)

(* The room of the records of one call: a machine of 1024 processors needs less. *)
stadef MACHINE_BYTES = 131072

macdef MACHINE_BYTES = 131072

(* The number itself stands here: patsopt gives a C array no size by a name for it. *)
typedef MachineBytes = @[byte][131072]

(* A group of processors, and processor p of one as bit p. *)
typedef ProcessorGroup = natLt(65536)
typedef ProcessorMask = ullint

(* Where a record starts, or ~1 for none; t is the end of what was written. *)
typedef RecordAt(t:int) = [o:int | o == ~1 || (0 <= o && o < t)] int(o)

(* The first record of a core with a processor of the group, from the one at o on. *)
fun next_core{t:nat | t <= MACHINE_BYTES}{o:nat | o <= t}(
    bytes: &MachineBytes,
    t: int(t),
    o: int(o),
    group: ProcessorGroup
):<> RecordAt(t)
(* The record behind the one at o, or t. *)
fun record_behind{t:nat | t <= MACHINE_BYTES}{o:nat | o < t}(
    bytes: &MachineBytes,
    t: int(t),
    o: int(o)
):<> [r:nat | o < r; r <= t] int(r)
(* The processors of the group in the record of a core at o. *)
fun core_mask{t:nat | t <= MACHINE_BYTES}{o:nat | o < t}(
    bytes: &MachineBytes,
    t: int(t),
    o: int(o),
    group: ProcessorGroup
):<> ProcessorMask

typedef CacheLevel = natLt(256)

(* A cache of data that a processor of mask is behind: its processors in the group, and its bytes; no processor
   and 0 for none. *)
typedef CacheFound = @{
    mask = ProcessorMask,
    bytes = Nat
}

fun cache_of{t:nat | t <= MACHINE_BYTES}(
    bytes: &MachineBytes,
    t: int(t),
    level: CacheLevel,
    group: ProcessorGroup,
    mask: ProcessorMask
):<> CacheFound
(* How many cores have a processor in mask. *)
fun cores_behind{t:nat | t <= MACHINE_BYTES}(
    bytes: &MachineBytes,
    t: int(t),
    group: ProcessorGroup,
    mask: ProcessorMask
):<> Nat
