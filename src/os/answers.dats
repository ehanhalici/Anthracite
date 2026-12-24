#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "effect/need.sats"
staload "os/answers.sats"

implement int_range_rejected(site, v) =
    println!("event=int_range status=rejected op=", site, " value=", v)

implement answered_flag(site, word) =
    if word < 0 then let
        val () = int_range_rejected{0,1}(site, word)
    in
        0
    end else if word <= 1 then
        word
    else let
        val () = int_range_rejected{0,1}(site, word)
    in
        1
    end

implement count_or_none(v) = if v >= 0 then v else ~1

implement zero_is_done(status) =
    if status = 0 then
        EffectDone()
    else
        EffectFailed(IngressIoFailed())

implement one_is_done(status) =
    if status = 1 then
        EffectDone()
    else
        EffectFailed(IngressIoFailed())

implement sub_second(v) =
    if v < 0 then let
        val () = int_range_rejected{0,999999999}("file_time", v)
    in
        0
    end else if v < 1000000000 then
        v
    else let
        val () = int_range_rejected{0,999999999}("file_time", v)
    in
        999999999
    end
