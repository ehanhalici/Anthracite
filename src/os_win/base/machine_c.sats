%{#
#include <windows.h>
%}

(* What Windows is asked about the processors: machine_win.dats alone imports this face. *)
staload "foundation/arith.sats"
staload "os/machine.sats"
staload "os_win/base/machine_records.sats"

(* Every int is 0 when the call failed; what a call writes is there when it did not, and only then. *)

(* GetLogicalProcessorInformationEx: the records of every kind. *)
macdef RelationAll = $extval(int, "RelationAll")

(* The records into the room; size is that of the room before the call and that of the records after it. *)
fun os_processor_records(
    kind: int,
    room: &MachineBytes >> _,
    size: &uint >> _
):<!wrt> int = "mac#GetLogicalProcessorInformationEx"

fun os_this_process():<> ptr = "mac#GetCurrentProcess"
fun os_this_thread():<> ptr = "mac#GetCurrentThread"

(* The processors the process may use, and those there are, both of its group; no bit for a process in more groups
   than one. *)
fun os_process_mask(
    process: ptr,
    allowed: &ullint? >> opt(ullint, r != 0),
    there: &ullint? >> opt(ullint, r != 0)
):<!wrt> #[r:int] int(r) = "mac#GetProcessAffinityMask"
(* The mask that was there before, 0 when it failed. *)
fun os_thread_mask(thread: ptr, mask: ullint):<!wrt> ullint = "mac#SetThreadAffinityMask"

typedef ProcessorNumber = $extype_struct "struct _PROCESSOR_NUMBER" of {
    Group = usint,
    Number = uchar
}

(* The processor the thread runs on now. *)
fun os_this_processor(
    processor: &ProcessorNumber? >> ProcessorNumber
):<!wrt> void = "mac#GetCurrentProcessorNumberEx"

macdef ALL_PROCESSOR_GROUPS = $extval(usint, "ALL_PROCESSOR_GROUPS")

(* The processors of a group, or of all. *)
fun os_processor_count(group: usint):<!wrt> uint = "mac#GetActiveProcessorCount"

(* ---- The limit of a job ---- *)

macdef JobObjectCpuRateControlInformation = $extval(int, "JobObjectCpuRateControlInformation")
macdef JOB_OBJECT_CPU_RATE_CONTROL_ENABLE = $extval(uint, "JOB_OBJECT_CPU_RATE_CONTROL_ENABLE")
macdef JOB_OBJECT_CPU_RATE_CONTROL_HARD_CAP = $extval(uint, "JOB_OBJECT_CPU_RATE_CONTROL_HARD_CAP")

(* JOBOBJECT_CPU_RATE_CONTROL_INFORMATION: the bits above, and with a hard cap the hundredths of a percent of all
   processors' time. *)
typedef RateLimit = @[uint][2]

macdef RATE_LIMIT_BYTES = 8

(* Of the job the process is in: job and written are the_null_ptr. It fails for a process in none. *)
fun os_job_rate(
    job: ptr,
    kind: int,
    limit: &RateLimit? >> opt(RateLimit, r != 0),
    size: uint,
    written: ptr
):<!wrt> #[r:int] int(r) = "mac#QueryInformationJobObject"

(* ---- What the survey found ---- *)

(* A core: the processors of it the program may use, and the bytes of second level cache a worker on it has for
   itself. *)
typedef Core = @{
    mask = ullint,
    share = [b:nat | b <= 1073741824] int(b)
}

(* What was found: how many cores, the first of the table, and the share of the machine's first. All zeros is a survey
   that was not made yet. *)
typedef MachineHead = @{
    lock = ptr,
    count = natLte(MACHINE_CORES),
    first_share = [b:nat | b <= 1073741824] int(b)
}

typedef Cores = @[Core][MACHINE_CORES]

(* A room in static storage is one block of words that starts as zeros, and its parts lie one behind the other in it,
   each from the byte on that is said here: a record of ATS has no arrays in it. *)
stadef CORES_AT = 16
stadef RECORDS_AT = 528

macdef CORES_AT = 16
macdef RECORDS_AT = 528

(* The number itself stands here: patsopt gives a C array no size by a name for it. *)
typedef MachineBlock = @[ullint][16450]

(* Its head, the cores, and the records they are read from. *)
viewdef MachineRoom(l:addr) =
    @(
        MachineHead @ l,
        Cores @ (l + CORES_AT * sizeof(byte)),
        MachineBytes @ (l + RECORDS_AT * sizeof(byte))
    )

(* An open lock is zeros; what is in the room is had from the lock alone. *)
fun os_machine_take{l:addr}(
    room: ptr(l)
):<!wrt>(MachineRoom(l) | void) = "mac#AcquireSRWLockExclusive"
fun os_machine_give{l:addr}(
    lent: MachineRoom(l) | room: ptr(l)
):<!wrt> void = "mac#ReleaseSRWLockExclusive"
