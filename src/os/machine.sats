(* The processors of the machine, as the worker pool asks for them (core_runtime/kernel/workers.dats).
   Implemented by the backend of the operating system, in the part linked into every program (its base
   directory). A core is a physical one, with all of its logical processors; core i is the one worker i
   runs on. Everything here is for the main thread, but machine_pin_self. *)

(* The most cores surveyed: the size of the pool. *)
stadef MACHINE_CORES = 32
typedef CoreIndex = natLt(MACHINE_CORES)
(* The most logical processors told apart. *)
stadef MACHINE_CPUS = 1024

(* What the system said about a limit on processor time: a limit, none, or something that is neither
   (the pool logs it: the survey runs under a lock, and nothing is logged under a lock). *)
datatype QuotaAnswer =
    | QuotaRead of ()
    | QuotaMalformed of ()

typedef MachineSurvey = @{
    (* the cores the program may use, but the one the main thread is on; those that share the last
       level of cache with it come first *)
    cores = natLte(MACHINE_CORES),
    (* how many processors' worth of time the program may take, 0 for no limit *)
    allowed = natLte(MACHINE_CPUS),
    quota = QuotaAnswer
}

(* Looks at the machine: once, before the first question below. *)
fun machine_survey():<1> MachineSurvey
(* The bytes of second level cache a worker on core i has for itself; for a core the survey did not
   find, those of the machine's first. *)
fun machine_cache_share(i: CoreIndex):<1> [b:nat | b <= 1073741824] int(b)
(* From now on the calling thread runs on core i alone; nothing for a core the survey did not find. *)
fun machine_pin_self(i: CoreIndex):<1> void

(* Reads how busy the processors have been since they started: false when the system does not tell. *)
fun machine_load_read():<1> bool

(* Nanoseconds: how long the processors of core i were busy between the kept reading and the last one,
   and how long that was; both 0 for a core the survey did not find. *)
stadef LOAD_NS_MAX = 4294967296000000000
typedef LoadNs = [v:int | ~LOAD_NS_MAX <= v; v <= LOAD_NS_MAX] llint(v)

fun machine_core_load(i: CoreIndex):<1> @(LoadNs, LoadNs)
(* The last reading is the one the next is held against. *)
fun machine_load_keep():<1> void
