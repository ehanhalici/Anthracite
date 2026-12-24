(* The bands of cpu_bands.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx_cpu/cpu_bands.sats"

(* An odd multiplier is undone by no other word, and the upper half folded into the lower one carries
   its bits on to the next step. *)
macdef DIGEST_FACTOR = 0x9E3779B97F4A7C15ull

implement{} digest_with(d, word) = let
    val p = (d lxor word) * DIGEST_FACTOR
in
    p lxor (p >> 32)
end

implement{} digest_with_uint(d, word) = digest_with(d, g0uint2uint_uint_ullint(word))

implement{} digest_with_int{v}(d, word) = digest_with_uint(d, g0int2uint_int_uint(word))

(* No frame has this digest: its bands start from another one. *)
macdef DIGEST_UNKNOWN = 0ull
macdef DIGEST_EMPTY = 1ull

fn band_unknown():<> Band = @{wanted = DIGEST_EMPTY, held = DIGEST_UNKNOWN, since = 0ull}

implement bands_make() = BANDS(1, 1, 1, mem_array_make_elt<Band>(i2sz(1), band_unknown()))

implement bands_free(bands) = let
    val+ ~BANDS(_, _, room, all) = bands
in
    mem_array_free<Band>(all, i2sz(room))
end

fun each_unknown{l:addr}{k,m:nat | k <= m; m <= PX_MAX}{i:nat | i <= k} .<k-i>. (
    all: !arrayptr(Band, l, m),
    k: int(k),
    i: int(i)
):<!wrt> void =
    if i < k then let
        val () = arrayptr_set_at(all, i, band_unknown())
    in
        each_unknown(all, k, i + 1)
    end else
        ()

implement bands_resize{h,g}(bands, rows) = let
    val k = (rows + (BAND_ROWS - 1)) / BAND_ROWS
    val+ ~BANDS(_, _, room, all) = bands
in
    if k <= room then let
        val () = each_unknown(all, k, 0)
    in
        BANDS(rows, k, room, all)
    end else let
        val () = mem_array_free<Band>(all, i2sz(room))
    in
        BANDS(rows, k, k, mem_array_make_elt<Band>(i2sz(k), band_unknown()))
    end
end

implement bands_begin{h}(bands) = let
    fun each{l:addr}{k,m:nat | k <= m; m <= PX_MAX}{i:nat | i <= k} .<k-i>. (
        all: !arrayptr(Band, l, m),
        k: int(k),
        i: int(i)
    ):<!wrt> void =
        if i < k then let
            val b = arrayptr_get_at(all, i)
            val () =
                arrayptr_set_at(all, i, @{wanted = DIGEST_EMPTY, held = b.held, since = b.since})
        in
            each(all, k, i + 1)
        end else
            ()

    val+ BANDS(_, k, _, all) = bands
in
    each(all, k, 0)
end

implement bands_forget{h}(bands) = let
    fun each{l:addr}{k,m:nat | k <= m; m <= PX_MAX}{i:nat | i <= k} .<k-i>. (
        all: !arrayptr(Band, l, m),
        k: int(k),
        i: int(i)
    ):<!wrt> void =
        if i < k then let
            val b = arrayptr_get_at(all, i)
            val () = arrayptr_set_at(
                all,
                i,
                @{wanted = b.wanted, held = DIGEST_UNKNOWN, since = b.since}
            )
        in
            each(all, k, i + 1)
        end else
            ()

    val+ BANDS(_, k, _, all) = bands
in
    each(all, k, 0)
end

fun each_touched{l:addr}{m:nat | m <= PX_MAX}{a,b:nat | a <= b; b <= m} .<b-a>. (
    all: !arrayptr(Band, l, m),
    a: int(a),
    b: int(b),
    d: Digest
):<!wrt> void =
    if a < b then let
        val band = arrayptr_get_at(all, a)
        val wanted = digest_with(band.wanted, d)
        val () = arrayptr_set_at(all, a, @{wanted = wanted, held = band.held, since = band.since})
    in
        each_touched(all, a + 1, b, d)
    end else
        ()

implement bands_touch{h}{y0,y1}(bands, y0, y1, d) = let
    val+ BANDS(_, k, _, all) = bands
    (* the band after the last one; none is touched when that is not past the first *)
    val last = min((y1 + (BAND_ROWS - 1)) / BAND_ROWS, k)
in
    each_touched(all, min(y0 / BAND_ROWS, last), last, d)
end

implement bands_digest{h}(bands) = let
    fun each{l:addr}{k,m:nat | k <= m; m <= PX_MAX}{i:nat | i <= k} .<k-i>. (
        all: !arrayptr(Band, l, m),
        k: int(k),
        i: int(i),
        d: Digest
    ):<> Digest =
        if i < k then let
            val b = arrayptr_get_at(all, i)
        in
            each(all, k, i + 1, digest_with(d, b.wanted))
        end else
            d

    val+ BANDS(_, k, _, all) = bands
in
    each(all, k, 0, DIGEST_EMPTY)
end

implement bands_take{h}(bands, age) = let
    fun each{l:addr}{k,m:nat | k <= m; m <= PX_MAX}{i:nat | i <= k} .<k-i>. (
        all: !arrayptr(Band, l, m),
        k: int(k),
        i: int(i),
        age: FrameAge,
        any: bool
    ):<!wrt> bool =
        if i < k then let
            val b = arrayptr_get_at(all, i)
        in
            if b.wanted = b.held then
                each(all, k, i + 1, age, any)
            else let
                val () = arrayptr_set_at(all, i, @{wanted = b.wanted, held = b.wanted, since = age})
            in
                each(all, k, i + 1, age, true)
            end
        end else
            any

    val+ BANDS(_, k, _, all) = bands
in
    each(all, k, 0, age, false)
end

(* The first band of i .. k that changed after a drawing, or k. *)
fun next_changed{l:addr}{k,m:nat | k <= m; m <= PX_MAX}{i:nat | i <= k} .<k-i>. (
    all: !arrayptr(Band, l, m),
    k: int(k),
    i: int(i),
    after: FrameAge
):<> [r:int | i <= r; r <= k] int(r) =
    if i < k then let
        val b = arrayptr_get_at(all, i)
    in
        if b.since > after then
            i
        else
            next_changed(all, k, i + 1, after)
    end else
        k

(* The first band of i .. k that did not, or k. *)
fun next_kept{l:addr}{k,m:nat | k <= m; m <= PX_MAX}{i:nat | i <= k} .<k-i>. (
    all: !arrayptr(Band, l, m),
    k: int(k),
    i: int(i),
    after: FrameAge
):<> [r:int | i <= r; r <= k] int(r) =
    if i < k then let
        val b = arrayptr_get_at(all, i)
    in
        if b.since > after then
            next_kept(all, k, i + 1, after)
        else
            i
    end else
        k

implement bands_changed{h}{y}(bands, y, after) = let
    val+ BANDS(rows, k, _, all) = bands
    val here = min(y / BAND_ROWS, k)
    val a = next_changed(all, k, here, after)
    val b = next_kept(all, k, a, after)
    val last = max(y, min(BAND_ROWS * b, rows))
in
    @{first = min(max(y, BAND_ROWS * a), last), last = last}
end
