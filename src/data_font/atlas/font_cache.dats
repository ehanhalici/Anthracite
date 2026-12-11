#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_cache_types.sats"
staload "data_font/private/font_cache.sats"
staload "data_font/atlas/private/font_cache_work.sats"

implement cache_get(f, cp, g) =
    cache_get_key(
        f,
        @{kind = CacheCodepoint(), value = cp, ppem = font_get_px(f), weight = WeightRegular()},
        g
    )

implement cache_put(f, cp, g) =
    cache_put_key(
        f,
        @{kind = CacheCodepoint(), value = cp, ppem = font_get_px(f), weight = WeightRegular()},
        g
    )

implement cache_put_key(f, key, g) = font_cache_write(f, font_cache_find(f, key), key, g)

(* Slot i of the 1024 cache slots is invalidated; left slots remain from i on. *)
fun clear{n,i:nat | i + n <= CACHE_SLOTS} .<n>. (left: int(n), f: !Font, i: int(i)): void =
    if left = 0 then
        ()
    else let
        val () = cache_s(f, i, 0, 0)
    in
        clear(left - 1, f, i + 1)
    end

implement clear_cache(f) = clear(1024, f, 0)
