#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/resources/font.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_cache_types.sats"
staload "data_font/private/font_cache.sats"
staload "data_font/atlas/private/font_cache_work.sats"
staload "data_font/private/font_math.sats"

fn next_slot(slot: CacheSlot):<> CacheSlot = if slot + 1 >= 1024 then 0 else slot + 1

fun query{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    key: FontCacheKey,
    g: &gmet >> _,
    slot: CacheSlot
):<1> natLte(1) =
    if left = 0 then let
        val () = fill_g(g, 0, 0, 0, 0, 0, 0, 0)
    in
        0
    end else let
        val row = cache_row(f, slot)
    in
        if font_cache_matches(row, key) then let
            val () = font_cache_read(row, g)
        in
            1
        end else
            query(left - 1, f, key, g, next_slot(slot))
    end

fun find{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    key: FontCacheKey,
    slot: CacheSlot,
    home: CacheSlot
):<1> CacheSlot =
    if left = 0 then
        home
    else let
        val row = cache_row(f, slot)
    in
        if row.used = 0 orelse font_cache_matches(row, key) then
            slot
        else
            find(left - 1, f, key, next_slot(slot), home)
    end

implement cache_get_key(f, key, g) = query(24, f, key, g, font_cache_hash(key))

implement font_cache_find(f, key) = let
    val home = font_cache_hash(key)
in
    find(24, f, key, home, home)
end
