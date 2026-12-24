#ifndef ANTHRACITE_W32_STATUS_HATS
#define ANTHRACITE_W32_STATUS_HATS

(* The int status of a call of Windows whose failure changes nothing for the caller (a window that is gone has no place to
   be moved to, a clipboard that is closed is closed): consumed here, by name. *)
fn call_done{v:int}(
    status: int(v)
):<> void = (* the caller goes on the same way whether or not it took effect *) seen_int(status)

#endif
