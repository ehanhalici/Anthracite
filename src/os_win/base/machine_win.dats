(* os/machine.sats over what Windows tells of the processors. The program stays in the group of processors its main
   thread runs in, 64 of them at most: a process has one unless it asks for more, and the pool is no larger. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/machine.sats"
staload "os_win/base/machine_c.sats"
staload "os_win/base/machine_records.sats"
#include "foundation/quotient.hats"
#include "foundation/checked_ix.hats"

(* The survey, in static storage. *)
var machine_block: MachineBlock?

(* Where it is: patsopt looks through an address taken where it is used, to what the block was declared as. *)
fn machine_room():<> [l:addr] ptr(l) = addr@ machine_block

typedef CoreCount = natLte(MACHINE_CORES)

(* ---- The program's processors ------------------------------------------------------------------- *)

(* The group and the bit of the processor this thread runs on. *)
typedef ThisProcessor = @{
    group = ProcessorGroup,
    mask = ProcessorMask
}

fn this_processor():<!wrt> ThisProcessor = let
    var processor: ProcessorNumber?
    val () = os_this_processor(processor)
    val group = int_word(g0uint2int_uint_int(g0uint2uint_usint_uint(processor.Group)))
    val number = int_word(uchar2int0(processor.Number))
    val group = (
        if group < 0 then
            0
        else if group < 65536 then
            group
        else
            0
    ): ProcessorGroup
in
    if number < 0 then
        @{group = group, mask = 1ULL}
    else if number < 64 then
        @{group = group, mask = g0uint_lsl_ullint(1ULL, number)}
    else
        @{group = group, mask = 1ULL}
end

(* The processors of its group the program may use: all when the system does not tell, or tells no one. *)
fn allowed_mask():<!wrt> ProcessorMask = let
    var allowed: ullint?
    var there: ullint?
in
    if os_process_mask(os_this_process(), allowed, there) != 0 then let
        prval () = opt_unsome(allowed)
        prval () = opt_unsome(there)
    in
        if allowed = 0ULL then
            g0uint_lnot_ullint(0ULL)
        else
            allowed
    end else let
        prval () = opt_unnone(allowed)
        prval () = opt_unnone(there)
    in
        g0uint_lnot_ullint(0ULL)
    end
end

(* The records of the machine's cores and caches, in the room: how many bytes of it they are, 0 when the system
   does not tell. *)
fn records_read(records: &MachineBytes):<!wrt> natLte(MACHINE_BYTES) = let
    var size: uint = i2u(MACHINE_BYTES)
in
    if int_word(os_processor_records(RelationAll, records, size)) = 0 then
        0
    else let
        val size = int_word(g0uint2int_uint_int(size))
    in
        if size < 0 then
            0
        else if size <= MACHINE_BYTES then
            size
        else
            0
    end
end

(* ---- Second level caches ------------------------------------------------------------------------- *)

macdef DEFAULT_L2_BYTES = 1048576
macdef SHARE_MAX = 1073741824

typedef Share = [b:nat | b <= 1073741824] int(b)

fn share_held(b: Nat):<> Share = if b < SHARE_MAX then b else SHARE_MAX

fn shared{b:nat}{c:pos}(bytes: int(b), cores: int(c)):<> Share = let
    prval () = quotient_le{b,c}()
in
    share_held(bytes / cores)
end

(* The part of its second level cache a worker on the core with these processors has: the logical processors of a core
   share it, but one of them alone runs a worker. *)
fn share_of{t:nat | t <= MACHINE_BYTES}(
    records: &MachineBytes,
    t: int(t),
    group: ProcessorGroup,
    mask: ProcessorMask
):<> Share = let
    val cache = cache_of(records, t, 2, group, mask)
    val bytes = cache.bytes
    val cores = cores_behind(records, t, group, cache.mask)
in
    if bytes = 0 then
        DEFAULT_L2_BYTES
    else if cores > 1 then
        shared(bytes, cores)
    else
        share_held(bytes)
end

(* The same of the first core of the machine. *)
fn first_share{t:nat | t <= MACHINE_BYTES}(
    records: &MachineBytes,
    t: int(t),
    group: ProcessorGroup
):<> Share = let
    val o = next_core(records, t, 0, group)
in
    if o < 0 then
        DEFAULT_L2_BYTES
    else
        share_of(records, t, group, core_mask(records, t, o, group))
end

(* ---- The cores -------------------------------------------------------------------------------------- *)

(* Which cores a scan takes: those that share the last level of cache with the main thread's processor first,
   then the rest. *)
datatype ScanPass =
    | NearCores
    | FarCores

(* What the scan knows of the program: its processors, the main thread's, and those behind the same last level of
   cache as that. *)
typedef Here = @{
    group = ProcessorGroup,
    allowed = ProcessorMask,
    main = ProcessorMask,
    near = ProcessorMask
}

fn meets(a: ProcessorMask, b: ProcessorMask):<> bool = g0uint_land_ullint(a, b) <> 0ULL

fn is_taken(mask: ProcessorMask, here: Here, pass: ScanPass):<> bool =
    if not(meets(mask, here.allowed)) then
        false
    else if meets(mask, here.main) then
        (* the main thread's own *)
        false
    else
        case+ pass of
        | NearCores() => meets(mask, here.near)
        | FarCores() => not(meets(mask, here.near))

(* The cores from the record at o on that the pass takes, n of them in the table before; how many are there
   then. *)
fun cores_scanned{t:nat | t <= MACHINE_BYTES}{o:nat | o <= t} .<t-o>. (
    cores: &Cores,
    records: &MachineBytes,
    t: int(t),
    o: int(o),
    here: Here,
    pass: ScanPass,
    n: CoreCount
):<!wrt> CoreCount =
    if n >= 32 then
        n
    else if o >= t then
        n
    else let
        val mask = core_mask(records, t, o, here.group)
        val next = record_behind(records, t, o)
    in
        if is_taken(mask, here, pass) then let
            val share = share_of(records, t, here.group, mask)
            val () = cores.[n] := @{mask = g0uint_land_ullint(mask, here.allowed), share = share}
        in
            cores_scanned(cores, records, t, next, here, pass, n + 1)
        end else
            cores_scanned(cores, records, t, next, here, pass, n)
    end

(* The last level of cache the main thread's processor is behind: the third, and all processors where there is none. *)
fn near_mask{t:nat | t <= MACHINE_BYTES}(
    records: &MachineBytes,
    t: int(t),
    processor: ThisProcessor
):<> ProcessorMask = let
    val cache = cache_of(records, t, 3, processor.group, processor.mask)
in
    if cache.mask = 0ULL then
        g0uint_lnot_ullint(0ULL)
    else
        cache.mask
end

fn cores_listed(cores: &Cores, records: &MachineBytes, first: &Share >> _):<!wrt> CoreCount = let
    val t = records_read(records)
    val processor = this_processor()
    val near = near_mask(records, t, processor)
    val here = @{
        group = processor.group,
        allowed = allowed_mask(),
        main = processor.mask,
        near = near
    }: Here
    val () = first := first_share(records, t, processor.group)
    val n = cores_scanned(cores, records, t, 0, here, NearCores(), 0)
in
    cores_scanned(cores, records, t, 0, here, FarCores(), n)
end

(* ---- The limit of a job --------------------------------------------------------------------------------- *)

typedef Allowed = @{
    count = natLte(MACHINE_CPUS),
    quota = QuotaAnswer
}

fn no_limit():<> Allowed = @{count = 0, quota = QuotaRead()}

fn cpus_held(n: Nat):<> natLte(MACHINE_CPUS) = if n <= 1024 then n else 1024

(* The rate is hundredths of a percent of all processors' time: so many of them, rounded up. *)
macdef RATE_WHOLE = 10000

fn rate_cpus(rate: uint):<!wrt> Allowed = let
    val rate = int_word(g0uint2int_uint_int(rate))
    val cpus = int_word(g0uint2int_uint_int(os_processor_count(ALL_PROCESSOR_GROUPS)))
in
    if rate < 1 then
        @{count = 0, quota = QuotaMalformed()}
    else if rate > RATE_WHOLE then
        @{count = 0, quota = QuotaMalformed()}
    else if cpus < 1 then
        no_limit()
    else if cpus > 100000 then
        no_limit()
    else let
        val (pf | product) = arith_mul_bounded{10000,100000}(rate, cpus)
        prval () = arith_mul_nat_bound{10000,100000}(pf)
    in
        @{count = cpus_held((product + (RATE_WHOLE - 1)) / RATE_WHOLE), quota = QuotaRead()}
    end
end

fn has_bits(word: uint, bits: uint):<> bool = g0uint_land(word, bits) = bits

(* A job may also share the time by weight, which is no limit. *)
fn job_allows():<!wrt> Allowed = let
    var limit: RateLimit?
    val size = i2u(RATE_LIMIT_BYTES)
    val capped =
        g0uint_lor(JOB_OBJECT_CPU_RATE_CONTROL_ENABLE, JOB_OBJECT_CPU_RATE_CONTROL_HARD_CAP)
in
    if os_job_rate(the_null_ptr, JobObjectCpuRateControlInformation, limit, size, the_null_ptr) != 0
    then let
        prval () = opt_unsome(limit)
        val flags = limit.[0]
        val rate = limit.[1]
        prval () = topize(limit)
    in
        if has_bits(flags, capped) then
            rate_cpus(rate)
        else
            no_limit()
    end else let
        prval () = opt_unnone(limit)
    in
        no_limit()
    end
end

(* ---- The face ----------------------------------------------------------------------------------------------- *)

implement machine_survey() = let
    val room = machine_room()
    val (at | ()) = os_machine_take(room)
    prval (head, cores, records) = at
    val at_cores = ptr_add<byte>(room, CORES_AT)
    val at_records = ptr_add<byte>(room, RECORDS_AT)
    val count = cores_listed(!at_cores, !at_records, room->first_share)
    val () = room->count := count
    val () = os_machine_give((head, cores, records) | room)
    val allowed = job_allows()
in
    @{cores = count, allowed = allowed.count, quota = allowed.quota}
end

implement machine_cache_share(i) = let
    val room = machine_room()
    val (at | ()) = os_machine_take(room)
    prval (head, cores, records) = at
    val at_cores = ptr_add<byte>(room, CORES_AT)
    val share = (
        if i < room->count then
            at_cores->[i].share
        else
            room->first_share
    ): Share
    val () = os_machine_give((head, cores, records) | room)
in
    share
end

implement machine_pin_self(i) = let
    val room = machine_room()
    val (at | ()) = os_machine_take(room)
    prval (head, cores, records) = at
    val at_cores = ptr_add<byte>(room, CORES_AT)
    val mask = (
        if i < room->count then
            at_cores->[i].mask
        else
            0ULL
    ): ullint
    val () = os_machine_give((head, cores, records) | room)
in
    if mask <> 0ULL then let
        (* a thread that cannot be kept on its core runs where the system puts it *)
        val _ = os_thread_mask(os_this_thread(), mask)
    in
    end
end

(* Windows tells how busy all processors together were, not each: the pool is told of none. *)
implement machine_load_read() = false

implement machine_core_load(i) = @(0LL, 0LL)

implement machine_load_keep() = ()
