(* FreeType's fixed-point arithmetic (freetype-2.14.3, 64-bit build) as exact integer operations:
   16.16 products and quotients (base/ftcalc.c, include/freetype/internal/ftcalc.h) and the 26.6
   pixel floor, ceiling and rounding (include/freetype/internal/ftobjs.h). Each operation states
   the magnitude bounds of its operands as static facts, so every product and sum is proven to fit
   64 bits; the result carries a bound the caller names (R), which the type checker verifies
   against the operand bounds. Rounding is FreeType's to the last bit: the glyph rasterizer built
   on these draws the same bytes as FreeType's unhinted grey rasterizer. *)
staload "foundation/arith.sats"
staload "foundation/doc_pixel.sats"

(* A 64-bit value within -r .. r. *)
typedef Fx(r:int) = [v:int | ~r <= v; v <= r] llint(v)

(* 2^62: a product of two operands below it in magnitude, plus a small term, fits 64 bits. *)
stadef FX_PRODUCT_MAX = 4611686018427387904

(* FT_MulFix (ftcalc.h:91, FT_MulFix_64): a * b / 2^16, the 64-bit product rounded half away
   from zero ((ab + 0x8000 + (ab >> 63)) >> 16 with an arithmetic shift). The bound R holds the
   result when A * B <= 2^16 R. *)
fun ft_mulfix
    {A,B,R:nat | A * B <= FX_PRODUCT_MAX; A * B <= 65536 * R; R <= FX_PRODUCT_MAX}
    {a,b:int | ~A <= a; a <= A; ~B <= b; b <= B}
(a: llint(a), b: llint(b)):<> Fx(R)

(* The exact product of two 64-bit values within A and B, within A * B. *)
fun fx_mul{A,B:nat | A * B <= FX_PRODUCT_MAX}{a,b:int | ~A <= a; a <= A; ~B <= b; b <= B}(
    a: llint(a),
    b: llint(b)
):<> Fx(A * B)

(* FT_DivFix (ftcalc.c:233): a * 2^16 / b rounded half away from zero, the signs moved out
   first; a zero divisor answers 0x7FFFFFFF with the sign of a. *)
fun ft_divfix
    {A,B,R:nat | 65536 * A + B <= R; 2147483647 <= R; R <= FX_PRODUCT_MAX}
    {a,b:int | ~A <= a; a <= A; ~B <= b; b <= B}
(a: llint(a), b: llint(b)):<> Fx(R)

(* FT_MulDiv (ftcalc.c:162): a * b / c rounded half away from zero, the signs moved out first;
   a zero divisor answers 0x7FFFFFFF with the sign of a * b. *)
fun ft_muldiv
    {A,B,C,R:nat |
        A <= FX_PRODUCT_MAX;
        B <= FX_PRODUCT_MAX;
        C <= FX_PRODUCT_MAX;
        A * B + C <= R;
        2147483647 <= R;
        R <= FX_PRODUCT_MAX
    }
    {a,b,c:int | ~A <= a; a <= A; ~B <= b; b <= B; ~C <= c; c <= C}
(a: llint(a), b: llint(b), c: llint(c)):<> Fx(R)

(* FT_SqrtFixed (ftcalc.c:880): the square root of a positive 16.16 value, rounded to the
   nearest. *)
fun ft_sqrt_fixed{v:pos | v <= I32_MAX}(v: llint(v)):<> [r:nat | r <= 16777217] llint(r)

(* The largest multiple-of-d step at or below x, as its index: floor(x / d), an arithmetic right
   shift when d is a power of two. *)
fun ft_floor_div{x:int | I32_MIN <= x; x <= I32_MAX}{d:pos}(
    x: int(x),
    d: int(d)
):<> [p:int | d * p <= x; x < d * p + d] int(p)

(* The 26.6 pixel of x (x >> 6, FT_PIX_FLOOR / 64), the first pixel edge at or past it
   ((x + 63) >> 6, FT_PIX_CEIL / 64) and the nearest one ((x + 32) >> 6, FT_PIX_ROUND / 64). *)
fun ft_pix_floor{x:int | ~1073741824 <= x; x <= 1073741824}(
    x: int(x)
):<> [p:int | 64 * p <= x; x < 64 * p + 64] int(p)
fun ft_pix_ceil{x:int | ~1073741824 <= x; x <= 1073741824}(
    x: int(x)
):<> [p:int | x <= 64 * p; 64 * p < x + 64] int(p)
fun ft_pix_round{x:int | ~1073741824 <= x; x <= 1073741824}(
    x: int(x)
):<> [p:int | 64 * p <= x + 32; x + 32 < 64 * p + 64] int(p)
