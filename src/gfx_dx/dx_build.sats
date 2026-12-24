(* The objects the device needs from its opening to its end: all of them, or none is kept. Each is made whatever became of
   the others, so the log names every one that failed. *)
staload "gfx_dx/dx_object.sats"
staload "gfx_dx/gpu_state.sats"

fun is_there{k:DxKind}{there:bool}(it: !Maybe(k, there)):<> bool(there)
fun maybe_free{k:DxKind}{there:bool}(it: Maybe(k, there)):<!ref,!wrt> void
fun both{a,b:bool}(a: bool(a), b: bool(b)):<> bool(a && b)

datavtype ProgramsBuilt =
    | ProgramsReady of Programs
    | ProgramsRefused of ()

fun programs_build(device: !Com(DkDevice)):<1> ProgramsBuilt
fun programs_free(programs: Programs):<!ref,!wrt> void

datavtype StatesBuilt =
    | StatesReady of States
    | StatesRefused of ()

fun states_build(device: !Com(DkDevice)):<1> StatesBuilt
fun states_free(states: States):<!ref,!wrt> void
(* Those that are not to be used after all. *)
fun states_drop(built: StatesBuilt):<!ref,!wrt> void

datavtype StoresBuilt =
    | StoresReady of Stores
    | StoresRefused of ()

fun stores_build(device: !Com(DkDevice)):<1> StoresBuilt
fun stores_free(stores: Stores):<!ref,!wrt> void
fun stores_drop(built: StoresBuilt):<!ref,!wrt> void
