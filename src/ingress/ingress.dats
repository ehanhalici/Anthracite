#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "ingress/ingress.sats"

(* skill.md 1. kural istisnasi: ATS2 soyut tip gerceklemesi (sats'taki absview). Kanit disi cast veya ham C yoktur:
   yetki yalnizca bir tip duzeyi isarettir, calisma zamaninda hicbir sey tasimaz. *)
assume Ingress = unit_v
assume WorkerIngress = unit_v

implement ingress_open() = (unit_v() | ())
primplement ingress_close(pf) = let prval unit_v() = pf in () end

implement ingress_worker_grant(pf | ) = (unit_v() | ())
primplement ingress_worker_return(pf, w) = let prval unit_v() = w in () end

implement ingress_error_name(e) = case+ e of
  | IngressIoFailed() => "io_failed"
  | IngressMissing() => "missing"
  | IngressTooLarge() => "too_large"
  | IngressBadUtf8() => "bad_utf8"
  | IngressOutOfRange() => "out_of_range"
  | IngressMalformed() => "malformed"

implement ingress_reject(kind, e, fallback) =
  println!("event=ingress kind=", kind, " status=rejected reason=", ingress_error_name(e), " fallback=", fallback)
