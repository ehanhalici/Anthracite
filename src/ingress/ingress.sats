(* Ingress: the only door between the outside world and the proven core.

   Every read from outside the process (files, X11 events, clipboard, environment,
   arguments, clock, fontconfig) and every write to it goes through a function of
   this module, and each of them asks for the linear capability `Ingress`. The
   capability is a view: it is erased at compile time, so holding it costs nothing,
   but the type checker makes sure no one without it reaches outside input.

   Only the imperative shell holds it (src/main.dats opens it once; the event loop and
   the application pass it down; module rule M006). The proven core never sees it, so
   it can only work on values that ingress has already turned into proven types, or on
   a visible Rejected result. This is the ATS2 counterpart of an IO monad. *)

(* Capability to touch the outside world. src/main.dats opens it exactly once (ATS023). *)
absview Ingress

(* A worker thread's own capability, granted by the shell for one job and returned
   when the job ends: a view cannot be shared between threads. *)
absview WorkerIngress

fun ingress_open(): (Ingress | void)
prfun ingress_close(pf: Ingress): void

fun ingress_worker_grant(pf: !Ingress | (*none*)): (WorkerIngress | void)
prfun ingress_worker_return(pf: !Ingress, w: WorkerIngress): void

(* Why outside input was rejected. Every rejection is logged once by ingress
   (event=ingress status=rejected); the caller then picks a named fallback. *)
datatype IngressError =
  | IngressIoFailed
  | IngressMissing
  | IngressTooLarge
  | IngressBadUtf8
  | IngressOutOfRange
  | IngressMalformed

fun ingress_error_name(e: IngressError): string

(* The one log line of a rejection: kind is the input (config.font_px, note, resize ...),
   fallback the name of the behaviour the caller chose instead (none when it drops it). *)
fun ingress_reject(kind: string, e: IngressError, fallback: string): void
