#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

(* The FontMatrix of a CFF glyph as FreeType reads and applies it (freetype-2.14.3): the numbers of
   the entry (cff/cffparse.c: cff_parse_real, cff_parse_fixed_dynamic, cff_parse_font_matrix), the
   normalisation and the join of the two dictionaries of a CID face (cff/cffobjs.c: cff_face_init)
   and the outline and advance through it (cff/cffgload.c: cff_slot_load). *)
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
staload "data_font/resources/font.sats"
staload "foundation/work_tally.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/raster/font_fixed.sats"
staload "data_font/raster/font_gray.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/raster/private/font_outline_cff.sats"
staload "data_font/raster/private/font_cff_matrix.sats"
#include "data_font/raster/private/font_outline_offset.hats"

(* ---- the numbers of the entry ---- *)

(* The digits of a real: the number n they spell and u, the power of ten past it (10 to the count
   of digits). A digit is taken only while n is below CFF_DIGITS_FULL. *)
stadef CFF_DIGITS_FULL = 214748364

macdef CFF_DIGITS_FULL_VALUE = 214748364LL

stadef CFF_DIGITS_MAX = 2147483648
stadef DIGITS(n:int,u:int) = 0 <= n && n <= CFF_DIGITS_MAX && n < u && (u <= 10 * n || u == 1)

(* A power of ten: the exponent of a real (at most 10009) with the digits left out and the digits
   past the point, each a half byte of the image. *)
stadef CFF_TENS_READ = 4294967296
stadef CFF_TENS_MAX = 68719476736

(* A number of the entry: value / 2^16 * 10^tens. *)
stadef CFF_VALUE_MAX = 281474976710656

typedef CffNumberOf(v:int,t:int) = @{
    value = llint(v),
    tens = llint(t)
}

stadef CFF_NUMBER(v:int,t:int) =
    ~CFF_VALUE_MAX <= v && v <= CFF_VALUE_MAX && ~CFF_TENS_MAX <= t && t <= CFF_TENS_MAX

typedef CffNumber = [v,t:int | CFF_NUMBER(v,t)] CffNumberOf(v, t)

(* Zero, whose power of ten is below that of every other number. *)
fn number_zero():<> CffNumber = @{value = 0LL, tens = 0LL - 68719476736LL}

(* n * 10^tens in 16.16 with at most five digits before the point; d is the power of ten of the
   digits that go below it. *)
fun number_reduced
    {n,u,d:nat | DIGITS(n,u); 1 <= n; 1 <= d; d <= u}
    {t:int | ~CFF_TENS_READ <= t; t <= CFF_TENS_READ + d}
    .<u-d>.
(n: llint(n), u: llint(u), d: llint(d), tens: llint(t)):<> CffNumber =
    if u > 100000LL * d then
        number_reduced(n, u, 10LL * d, tens + 1LL)
    else if n / d > 32767LL then let
        val value = ft_divfix{2147483648,214748364810,CFF_VALUE_MAX}(n, 10LL * d)
    in
        @{value = value, tens = tens + 1LL}
    end else let
        val value = ft_divfix{2147483648,214748364810,CFF_VALUE_MAX}(n, d)
    in
        @{value = value, tens = tens}
    end

(* A number of fewer than five digits takes zeros from a positive power of ten first. *)
fun number_scaled
    {n,u:nat | DIGITS(n,u); 1 <= n}
    {t:int | ~CFF_TENS_READ <= t; t <= CFF_TENS_READ}
    .<max(0,100000-u)>.
(n: llint(n), u: llint(u), tens: llint(t)):<> CffNumber =
    if u >= 100000LL then
        number_reduced(n, u, 1LL, tens)
    else if tens > 0LL then
        number_scaled(10LL * n, 10LL * u, tens - 1LL)
    else
        number_reduced(n, u, 1LL, tens)

(* A minus sign may stand anywhere before the point. *)
datatype CffSign =
      CffPositive
    | CffNegative

fn number_signed(x: CffNumber, sign: CffSign):<> CffNumber =
    case+ sign of
    | CffPositive() => x
    | CffNegative() => @{value = 0LL - x.value, tens = x.tens}

(* The bytes of an entry of the image: l of them at o. *)
typedef CffEntryOf(n:int,o:int,l:int) = @{
    image = int(n),
    offset = int(o),
    length = int(l)
}

(* What is read of a real so far: its digits and power of ten after q half bytes. *)
typedef CffRealOf(n:int,u:int,t:int) = @{
    digits = llint(n),
    past = llint(u),
    tens = llint(t),
    sign = CffSign
}

stadef CFF_REAL(n:int,u:int,t:int,q:int) = DIGITS(n, u) && ~q <= t && t <= q

fn half_byte{n,o,l,q:nat | o + l <= n; l <= SZ_MAX; q < 2 * l}(
    f: !Font,
    e: CffEntryOf(n, o, l),
    q: int(q)
):<1> [v:nat | v <= 15] int(v) = let
    val byte = file_u8_at(f, e.image, offset_in(e.image, e.offset, q / 2))
in
    if q % 2 = 0 then byte / 16 else byte % 16
end

(* The number of a real whose exponent is e: 0 whatever the exponent when it has no digit. *)
fn real_number
    {n,u,t:int | DIGITS(n,u); ~2147483648 <= t; t <= 2147483648}
    {e:int | ~10009 <= e; e <= 10009}
(r: CffRealOf(n, u, t), e: llint(e)):<> CffNumber =
    if r.digits = 0LL then
        number_zero()
    else
        number_signed(number_scaled(r.digits, r.past, r.tens + e), r.sign)

(* An exponent past 1000: the largest number, or 0 for a negative one. *)
fn real_beyond{n,u,t:int}(r: CffRealOf(n, u, t), exponent: CffSign):<> CffNumber =
    if r.digits = 0LL then
        number_zero()
    else
        case+ exponent of
        | CffPositive() => number_signed(@{value = 2147483647LL, tens = 0LL}, r.sign)
        | CffNegative() => number_zero()

(* The half bytes of a real from the q-th on; one that leaves the entry is 0. *)
fun real_exponent
    {n,o,l,q:nat | o + l <= n; l <= SZ_MAX; q <= 2 * l}
    {d,u,t:int | DIGITS(d,u); ~2147483648 <= t; t <= 2147483648}
    {x:nat | x <= 10009}
    .<2*l-q>.
(
    f: !Font,
    e: CffEntryOf(n, o, l),
    q: int(q),
    r: CffRealOf(d, u, t),
    exponent: CffSign,
    x: int(x)
):<1> CffNumber =
    if q >= 2 * e.length then
        number_zero()
    else let
        val v = half_byte(f, e, q)
    in
        if v > 9 then (
            case+ exponent of
            | CffPositive() => real_number(r, g1int2int_int_llint(x))
            | CffNegative() => real_number(r, 0LL - g1int2int_int_llint(x))
        ) else if x > 1000 then
            real_beyond(r, exponent)
        else
            real_exponent(f, e, q + 1, r, exponent, 10 * x + v)
    end

(* The half byte v that ended the digits: an exponent, or the end of the number. *)
fn real_ended
    {n,o,l,q:nat | o + l <= n; l <= SZ_MAX; q <= 2 * l}
    {d,u,t:int | DIGITS(d,u); ~2147483648 <= t; t <= 2147483648}
    {v:int}
(f: !Font, e: CffEntryOf(n, o, l), q: int(q), r: CffRealOf(d, u, t), v: int(v)):<1> CffNumber =
    if v = 11 then
        real_exponent(f, e, q, r, CffPositive(), 0)
    else if v = 12 then
        real_exponent(f, e, q, r, CffNegative(), 0)
    else
        real_number(r, 0LL)

(* One more digit v behind those of r; a zero ahead of every other digit is none. *)
fn real_digit{d,u,t,v,s:int | DIGITS(d,u); d < CFF_DIGITS_FULL; 0 <= v; v <= 9}(
    r: CffRealOf(d, u, t),
    v: int(v),
    tens: llint(s)
):<> [p:int | DIGITS(10 * d + v,p)] CffRealOf(10 * d + v, p, s) = let
    val digits = 10LL * r.digits + g1int2int_int_llint(v)
in
    if digits = 0LL then
        @{digits = digits, past = 1LL, tens = tens, sign = r.sign}
    else
        @{digits = digits, past = 10LL * r.past, tens = tens, sign = r.sign}
end

fn real_tens{d,u,t,s:int}(r: CffRealOf(d, u, t), tens: llint(s)):<> CffRealOf(d, u, s) =
    @{digits = r.digits, past = r.past, tens = tens, sign = r.sign}

(* The digits past the point: c of them taken, at most nine; the rest are left out. *)
fun real_fraction
    {n,o,l,q:nat | o + l <= n; l <= SZ_MAX; q <= 2 * l}
    {d,u,t:int | CFF_REAL(d,u,t,q)}
    {c:nat | c <= 9}
    .<2*l-q>.
(f: !Font, e: CffEntryOf(n, o, l), q: int(q), r: CffRealOf(d, u, t), taken: int(c)):<1> CffNumber =
    if q >= 2 * e.length then
        number_zero()
    else let
        val v = half_byte(f, e, q)
    in
        if v > 9 then
            real_ended(f, e, q + 1, r, v)
        else if taken >= 9 then
            real_fraction(f, e, q + 1, r, taken)
        else if r.digits >= CFF_DIGITS_FULL_VALUE then
            real_fraction(f, e, q + 1, r, taken)
        else let
            val next = real_digit(r, v, r.tens - 1LL)
        in
            if next.digits > 0LL then
                real_fraction(f, e, q + 1, next, taken + 1)
            else
                real_fraction(f, e, q + 1, next, taken)
        end
    end

(* The digits before the point; one past the full number is a power of ten. *)
fun real_integer
    {n,o,l,q:nat | o + l <= n; l <= SZ_MAX; q <= 2 * l}
    {d,u,t:int | CFF_REAL(d,u,t,q)}
    .<2*l-q>.
(f: !Font, e: CffEntryOf(n, o, l), q: int(q), r: CffRealOf(d, u, t)):<1> CffNumber =
    if q >= 2 * e.length then
        number_zero()
    else let
        val v = half_byte(f, e, q)
    in
        if v = 14 then
            real_integer(
                f,
                e,
                q + 1,
                @{digits = r.digits, past = r.past, tens = r.tens, sign = CffNegative()}
            )
        else if v = 10 then
            real_fraction(f, e, q + 1, r, 0)
        else if v > 9 then
            real_ended(f, e, q + 1, r, v)
        else if r.digits >= CFF_DIGITS_FULL_VALUE then
            real_integer(f, e, q + 1, real_tens(r, r.tens + 1LL))
        else
            real_integer(f, e, q + 1, real_digit(r, v, r.tens))
    end

(* The power of ten past a natural. *)
fun power_past{n,u:nat | 1 <= u; n <= 2147483647; u <= 10 * n || u == 1} .<max(0,n+1-u)>. (
    n: llint(n),
    u: llint(u)
):<> [p:nat | DIGITS(n,p)] llint(p) = if n < u then u else power_past(n, 10LL * u)

(* An integer of the entry; one of more than five digits loses the ones below them. *)
fn integer_number{v:int | I32_MIN <= v; v <= I32_MAX}(v: llint(v)):<> CffNumber =
    if v = 0LL then
        number_zero()
    else if v < 0LL then
        @{value = 65536LL * v, tens = 0LL}
    else
        number_reduced(v, power_past(v, 1LL), 1LL, 0LL)

(* The number at p of the entry and where the next one starts; past the end it is 0. *)
typedef CffReadOf(l:int) = [q:nat | q <= l] @{
    number = CffNumber,
    next = int(q)
}

fn number_at{n,o,l,p:nat | o + l <= n; l <= SZ_MAX; p <= l}(
    f: !Font,
    e: CffEntryOf(n, o, l),
    p: int(p)
):<1> CffReadOf(l) =
    if p >= e.length then
        @{number = number_zero(), next = p}
    else let
        val step = font_cff_operand(f, e.image, e.offset, e.length, p)
    in
        if file_u8_at(f, e.image, offset_in(e.image, e.offset, p)) = 30 then let
            val start = @{digits = 0LL, past = 1LL, tens = 0LL, sign = CffPositive()}
        in
            @{number = real_integer(f, e, 2 * p + 2, start), next = step.next}
        end else
            @{number = integer_number(llint_of_any_int(step.value)), next = step.next}
    end

(* ---- the matrix ---- *)

(* A matrix in 16.16 (xx xy / yx yy) with its offset, in units of which upm make an em. *)
typedef CffMatrixIn(m:int) = @{
    xx = Fx(m),
    xy = Fx(m),
    yx = Fx(m),
    yy = Fx(m),
    x = Fx(m),
    y = Fx(m),
    upm = Fx(m)
}

(* A matrix with the largest magnitude m of its parts: one comparison of m bounds them all. *)
typedef CffSized = [m:nat | m <= FX_PRODUCT_MAX] @{
    largest = llint(m),
    matrix = CffMatrixIn(m)
}

fn larger{w:nat | w <= FX_PRODUCT_MAX}{m,v:int | 0 <= m; m <= w; ~w <= v; v <= w}(
    m: llint(m),
    v: llint(v)
):<> [r:int | m <= r; v <= r; ~v <= r; r <= w] llint(r) =
    if v > m then
        v
    else if 0LL - v > m then
        0LL - v
    else
        m

fn sized{w:nat | w <= FX_PRODUCT_MAX}(m: CffMatrixIn(w)):<> CffSized = let
    val @{xx = xx, xy = xy, yx = yx, yy = yy, x = x, y = y, upm = upm} = m
    val row = larger{w}(larger{w}(larger{w}(larger{w}(0LL, xx), xy), yx), yy)
    val largest = larger{w}(larger{w}(larger{w}(row, x), y), upm)
in
    @{largest = largest, matrix = @{xx = xx, xy = xy, yx = yx, yy = yy, x = x, y = y, upm = upm}}
end

(* What a part of a matrix holds as FreeType reads it, and what one of a matrix that places a glyph
   holds: 8192 times the scale of the y axis, so that every product below stays inside 64 bits. *)
stadef CFF_WORD = 2147483647

macdef CFF_WORD_VALUE = 2147483647LL

stadef CFF_PLACED = 536870912

macdef CFF_PLACED_VALUE = 536870912LL

fn matrix_plain{u:nat | u <= CFF_PLACED}(upm: llint(u)):<> CffMatrixIn(CFF_PLACED) =
    @{xx = 65536LL, xy = 0LL, yx = 0LL, yy = 65536LL, x = 0LL, y = 0LL, upm = upm}

(* The larger of two powers of ten, and the smaller. *)
fn tens_over{a,b:int}(a: llint(a), b: llint(b)):<> [r:int | r == max(a,b)] llint(r) =
    if a > b then a else b

fn tens_under{a,b:int}(a: llint(a), b: llint(b)):<> [r:int | r == min(a,b)] llint(r) =
    if a < b then a else b

(* 10^k. *)
fn ten_to{k:nat | k <= 9}(k: llint(k)):<> [r:pos | r <= 1000000000] llint(r) =
    if k = 0LL then
        1LL
    else if k = 1LL then
        10LL
    else if k = 2LL then
        100LL
    else if k = 3LL then
        1000LL
    else if k = 4LL then
        10000LL
    else if k = 5LL then
        100000LL
    else if k = 6LL then
        1000000LL
    else if k = 7LL then
        10000000LL
    else if k = 8LL then
        100000000LL
    else
        1000000000LL

(* A number under the largest power of ten hi of the entry; a 0 takes hi itself. *)
typedef CffLevelled(hi:int) =
    [v,t:int | ~CFF_VALUE_MAX <= v; v <= CFF_VALUE_MAX; ~CFF_TENS_MAX <= t; t <= hi] CffNumberOf(
        v,
        t
    )

fn levelled{v,t,hi:int | CFF_NUMBER(v,t); t <= hi}(
    n: CffNumberOf(v, t),
    hi: llint(hi)
):<> CffLevelled(hi) =
    if n.value = 0LL then
        @{value = 0LL, tens = hi}
    else
        n

(* A number over the power of ten hi, at most nine above its own, rounded half away from zero. *)
stadef CFF_SHARED = 562949953421312

fn shared
    {v,t,hi:int |
        ~CFF_VALUE_MAX <= v;
        v <= CFF_VALUE_MAX;
        t <= hi;
        hi - t <= 9;
        ~CFF_TENS_MAX <= t;
        hi <= 0
    }
(n: CffNumberOf(v, t), hi: llint(hi)):<> Fx(CFF_SHARED) =
    ft_muldiv{CFF_VALUE_MAX,1,1000000000,CFF_SHARED}(n.value, 1LL, ten_to(hi - n.tens))

fn half_down{v,m:int | 0 <= m; m <= CFF_WORD; ~m - 1 <= v; v <= m}(
    v: int(v)
):<> [r:int | ~ndiv(m,2) - 1 <= r; r <= ndiv(m,2)] int(r) = ft_floor_div(v, 2)

(* FT_Matrix_Check: whether 32 |det| exceeds the sum of the squares, both taken over the entries
   halved until the largest, m, is below 2^13. *)
fun matrix_usable
    {m:nat | m <= CFF_WORD}
    {xx,xy,yx,yy:int |
        ~m - 1 <= xx;
        xx <= m;
        ~m - 1 <= xy;
        xy <= m;
        ~m - 1 <= yx;
        yx <= m;
        ~m - 1 <= yy;
        yy <= m
    }
    .<m>.
(m: int(m), xx: int(xx), xy: int(xy), yx: int(yx), yy: int(yy)):<> bool =
    if m >= 8192 then
        matrix_usable(
            m / 2,
            half_down{xx,m}(xx),
            half_down{xy,m}(xy),
            half_down{yx,m}(yx),
            half_down{yy,m}(yy)
        )
    else let
        val a = g1int2int_int_llint(xx)
        val b = g1int2int_int_llint(xy)
        val c = g1int2int_int_llint(yx)
        val d = g1int2int_int_llint(yy)
        val det = fx_mul{8192,8192}(a, d) - fx_mul{8192,8192}(b, c)
        val squares =
            fx_mul{8192,8192}(a, a)
                + fx_mul{8192,8192}(b, b)
                + fx_mul{8192,8192}(c, c)
                + fx_mul{8192,8192}(d, d)
    in
        if det >= 0LL then
            32LL * det > squares
        else
            32LL * (0LL - det) > squares
    end

(* The entry as the matrix FreeType keeps: over the power of ten of its largest number, which says how
   many units make an em. One whose numbers lie too far apart, or that flattens the glyph, is the
   plain matrix of an em of one unit. *)
fn matrix_kept(m: CffSized):<> CffMatrixIn(CFF_WORD) =
    if m.largest > CFF_WORD_VALUE then
        matrix_plain(1LL)
    else let
        val @{xx = xx, xy = xy, yx = yx, yy = yy, x = _, y = _, upm = _} = m.matrix
        val most = int_of_llint(larger{CFF_WORD}(
            larger{CFF_WORD}(larger{CFF_WORD}(larger{CFF_WORD}(0LL, xx), xy), yx),
            yy
        ))
    in
        if matrix_usable(
            most,
            int_of_llint(xx),
            int_of_llint(xy),
            int_of_llint(yx),
            int_of_llint(yy)
        )
        then
            m.matrix
        else
            matrix_plain(1LL)
    end

fn entry_matrix(
    xx: CffNumber,
    yx: CffNumber,
    xy: CffNumber,
    yy: CffNumber,
    x: CffNumber,
    y: CffNumber
):<> CffMatrixIn(CFF_WORD) = let
    val hi = tens_over(
        tens_over(tens_over(xx.tens, yx.tens), tens_over(xy.tens, yy.tens)),
        tens_over(x.tens, y.tens)
    )
in
    if hi > 0LL then
        matrix_plain(1LL)
    else if hi < 0LL - 9LL then
        matrix_plain(1LL)
    else let
        val xx = levelled(xx, hi)
        val yx = levelled(yx, hi)
        val xy = levelled(xy, hi)
        val yy = levelled(yy, hi)
        val x = levelled(x, hi)
        val y = levelled(y, hi)
        val lo = tens_under(
            tens_under(tens_under(xx.tens, yx.tens), tens_under(xy.tens, yy.tens)),
            tens_under(x.tens, y.tens)
        )
    in
        if hi - lo > 9LL then
            matrix_plain(1LL)
        else
            matrix_kept(sized{CFF_SHARED}(@{
                xx = shared(xx, hi),
                xy = shared(xy, hi),
                yx = shared(yx, hi),
                yy = shared(yy, hi),
                x = shared(x, hi),
                y = shared(y, hi),
                upm = ten_to(0LL - hi)
            }))
    end
end

(* The six numbers of the entry are xx yx xy yy x y. *)
fn matrix_read(f: !Font, slot: SfntCffMatrixSlot):<1> CffMatrixIn(CFF_WORD) = let
    val e = @{image = slot.image, offset = slot.offset, length = slot.length}
    val xx = number_at(f, e, 0)
    val yx = number_at(f, e, xx.next)
    val xy = number_at(f, e, yx.next)
    val yy = number_at(f, e, xy.next)
    val x = number_at(f, e, yy.next)
    val y = number_at(f, e, x.next)
in
    entry_matrix(xx.number, yx.number, xy.number, yy.number, x.number, y.number)
end

(* ---- placing ---- *)

stadef CFF_WIDE = 281474976710656

(* The size a matrix is normalised by: |yy|, or |yx| when yy is 0. *)
fn axis_size(yy: Fx(CFF_WORD), yx: Fx(CFF_WORD)):<> Fx(CFF_WORD) =
    if yy > 0LL then
        yy
    else if yy < 0LL then
        0LL - yy
    else if yx > 0LL then
        yx
    else
        0LL - yx

(* The matrix over the size of its y axis, which goes to the units of the em: the first step of
   cff_face_init for either dictionary. *)
fn normalised(m: CffMatrixIn(CFF_WORD)):<> CffMatrixIn(CFF_WIDE) = let
    val size = axis_size(m.yy, m.yx)
in
    @{
        xx = ft_divfix{CFF_WORD,CFF_WORD,CFF_WIDE}(m.xx, size),
        xy = ft_divfix{CFF_WORD,CFF_WORD,CFF_WIDE}(m.xy, size),
        yx = ft_divfix{CFF_WORD,CFF_WORD,CFF_WIDE}(m.yx, size),
        yy = ft_divfix{CFF_WORD,CFF_WORD,CFF_WIDE}(m.yy, size),
        x = ft_divfix{CFF_WORD,CFF_WORD,CFF_WIDE}(m.x, size),
        y = ft_divfix{CFF_WORD,CFF_WORD,CFF_WIDE}(m.y, size),
        upm = ft_divfix{CFF_WORD,CFF_WORD,CFF_WIDE}(m.upm, size)
    }
end

fn whole_units(v: Fx(CFF_PLACED)):<> Fx(CFF_PLACED) =
    g1int2int_int_llint(ft_floor_div(int_of_llint(v), 65536))

(* The offset in whole units of the em, the second step. *)
fn offset_whole(m: CffMatrixIn(CFF_PLACED)):<> CffMatrixIn(CFF_PLACED) =
    @{
        xx = m.xx,
        xy = m.xy,
        yx = m.yx,
        yy = m.yy,
        x = whole_units(m.x),
        y = whole_units(m.y),
        upm = m.upm
    }

(* The units two matrices share when they are joined: the smaller of theirs, or 1 when either has no
   more. *)
stadef CFF_SHARED_SCALE = 35184372088832

fn shared_units(a: Fx(CFF_PLACED), b: Fx(CFF_WORD)):<> Fx(CFF_PLACED) =
    if a <= 1LL then
        1LL
    else if b <= 1LL then
        1LL
    else if a < b then
        a
    else
        b

stadef CFF_JOINED = 1152956688978935808

fn part(a: Fx(CFF_PLACED), b: Fx(CFF_WORD), scale: Fx(CFF_SHARED_SCALE)):<> Fx(CFF_JOINED) =
    ft_muldiv{CFF_PLACED,CFF_WORD,CFF_SHARED_SCALE,CFF_JOINED}(a, b, scale)

(* a b + c d over the shared scale. *)
fn joined(
    a: Fx(CFF_PLACED),
    b: Fx(CFF_WORD),
    c: Fx(CFF_PLACED),
    d: Fx(CFF_WORD),
    scale: Fx(CFF_SHARED_SCALE)
):<> Fx(FX_PRODUCT_MAX) = part(a, b, scale) + part(c, d, scale)

(* The matrix of a font dictionary under the one of the top dictionary
   (FT_Matrix_Multiply_Scaled, FT_Vector_Transform_Scaled). *)
fn matrix_joined(
    top: CffMatrixIn(CFF_PLACED),
    sub: CffMatrixIn(CFF_WORD)
):<> CffMatrixIn(FX_PRODUCT_MAX) = let
    val units = shared_units(top.upm, sub.upm)
    val scale = 65536LL * units
in
    @{
        xx = joined(top.xx, sub.xx, top.xy, sub.yx, scale),
        xy = joined(top.xx, sub.xy, top.xy, sub.yy, scale),
        yx = joined(top.yx, sub.xx, top.yy, sub.yx, scale),
        yy = joined(top.yx, sub.xy, top.yy, sub.yy, scale),
        x = joined(top.xx, sub.x, top.xy, sub.y, scale),
        y = joined(top.yx, sub.x, top.yy, sub.y, scale),
        upm = part(top.upm, sub.upm, units)
    }
end

(* A coordinate or an advance through one row of the matrix. *)
fn through(v: Fx(65535), a: Fx(CFF_PLACED)):<> Fx(CFF_PLACED) =
    ft_mulfix{65535,CFF_PLACED,CFF_PLACED}(v, a)

fn at_size(v: Fx(1610612736), scale: FtScale):<> Outline26 =
    outline26_wide(ft_mulfix{1610612736,FT_SCALE_MAX,FX_PRODUCT_MAX}(v, scale))

(* Points i .. i + n - 1 through the matrix, moved by its offset and taken to the size. *)
fun place_points{n,i:nat | i + n <= POINT_LIMIT} .<n>. (
    n: int(n),
    f: !Font,
    i: int(i),
    m: CffMatrixIn(CFF_PLACED),
    scale: FtScale
):<1> void =
    if n = 0 then
        ()
    else let
        val x = g1int2int_int_llint(outline26_of(pt_x(f, i)))
        val y = g1int2int_int_llint(outline26_of(pt_y(f, i)))
        val () = pt_set(
            f,
            i,
            at_size(through(x, m.xx) + through(y, m.xy) + m.x, scale),
            at_size(through(x, m.yx) + through(y, m.yy) + m.y, scale),
            pt_on(f, i)
        )
    in
        place_points(n - 1, f, i + 1, m, scale)
    end

fn advance_units{g:nat}(f: !Font, gid: int(g)):<1> Fx(65535) =
    g1int2int_int_llint((hmtx_metrics(f, gid)).advance)

fn placed{g:nat}(
    f: !Font,
    gid: int(g),
    m: CffMatrixIn(CFF_PLACED),
    scale: FtScale
):<1> Advance26 = let
    val () = place_points(font_get_point_count(f), f, 0, m, scale)
    val advance = through(advance_units(f, gid), m.xx) + m.x
in
    advance26_of(ft_mulfix{1073741824,FT_SCALE_MAX,FX_PRODUCT_MAX}(advance, scale))
end

(* The glyph is empty and keeps the advance of the hmtx table. *)
fn unplaced{g:nat}(f: !Font, gid: int(g), scale: FtScale):<1> Advance26 = let
    val () = cff_outline_refused(f, CffFontMatrix())
in
    advance26_of(ft_mulfix{65535,FT_SCALE_MAX,FX_PRODUCT_MAX}(advance_units(f, gid), scale))
end

(* The font dictionary's own matrix m placing a glyph: it is measured against the units of the top
   dictionary, which the scale of the face stands for. *)
fn place_keyed{g:nat}(
    f: !Font,
    gid: int(g),
    m: CffMatrixIn(FX_PRODUCT_MAX),
    top_upm: Fx(CFF_PLACED),
    scale: FtScale
):<1> Advance26 = let
    val whole = sized{FX_PRODUCT_MAX}(m)
in
    if whole.largest > CFF_WORD_VALUE then
        unplaced(f, gid, scale)
    else let
        val own = sized{CFF_WIDE}(normalised(whole.matrix))
    in
        if own.largest > CFF_PLACED_VALUE then
            unplaced(f, gid, scale)
        else let
            val fitted = ft_muldiv{FT_SCALE_MAX,CFF_PLACED,CFF_PLACED,FX_PRODUCT_MAX}(
                scale,
                top_upm,
                own.matrix.upm
            )
        in
            if fitted < 0LL then
                unplaced(f, gid, scale)
            else if fitted > 402661376LL then
                unplaced(f, gid, scale)
            else
                placed(f, gid, offset_whole(own.matrix), fitted)
        end
    end
end

(* A font dictionary without a matrix takes the top one, whose offset is then made whole a second time
   (cff_face_init, both loops); one with a matrix is joined to it when the top dictionary has one. *)
fn place_under{g:nat}(
    f: !Font,
    gid: int(g),
    top: CffMatrixIn(CFF_PLACED),
    m: SfntCffMatrices,
    scale: FtScale
):<1> Advance26 =
    case+ m.keying of
    | CffNameKeyed() => placed(f, gid, top, scale)
    | CffCidKeyed() => let
            val e = m.sub
        in
            if not(e.present) then
                placed(f, gid, offset_whole(top), scale)
            else let
                val own = matrix_read(f, e)
            in
                if m.top.present then
                    place_keyed(f, gid, matrix_joined(top, own), top.upm, scale)
                else
                    place_keyed(f, gid, own, top.upm, scale)
            end
        end

implement cff_place_glyph(f, gid, scale) = let
    val m = font_cff_glyph_matrices(f, gid)
in
    if m.top.present then let
        val top = sized{CFF_WIDE}(normalised(matrix_read(f, m.top)))
    in
        if top.largest > CFF_PLACED_VALUE then
            unplaced(f, gid, scale)
        else
            place_under(f, gid, offset_whole(top.matrix), m, scale)
    end else
        place_under(f, gid, matrix_plain(g1int2int_int_llint(font_get_units(f))), m, scale)
end
