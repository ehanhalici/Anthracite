#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "os/changes.sats"

implement changes_free(xs) = let
    fun walk{n:nat} .<n>. (xs: Changes(n)): void =
        case+ xs of
        | ~ChangesNil() => ()
        | ~ChangesCons(p, rest) => let
                val () = buf_free(p)
            in
                walk(rest)
            end
in
    walk(xs)
end
