(* FreeType's fixed-point arithmetic (data_font/raster/font_fixed.sats) against values computed
   with FreeType's own formulas (freetype-2.14.3 ftcalc.h FT_MulFix_64, ftcalc.c FT_DivFix and
   FT_MulDiv and FT_SqrtFixed, the ftobjs.h pixel macros) and the exact products the rasterizer's DDA takes:
   half-way cases, negative operands, zero divisors and the ends of the operand ranges. The vector
   lengths (data_font/raster/font_hypot.sats) are what freetype-2.14.3's FT_Vector_Length answers:
   on an axis, in every quadrant, the smallest and the largest matrix entries. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
staload "data_font/raster/font_fixed.sats"
staload "data_font/raster/font_hypot.sats"

fun expect(name: string, got: llint, want: llint): [x:nat | x <= 1] int(x) = let
    val miss = test_miss(got = want)
    val () =
        if miss > 0 then
            println!(
                "event=font_fixed_contract status=failed case=",
                name,
                " got=",
                got,
                " want=",
                want
            )
        else
            ()
in
    miss
end

fun expect_int(name: string, got: int, want: int): [x:nat | x <= 1] int(x) = let
    val miss = test_miss(got = want)
    val () =
        if miss > 0 then
            println!(
                "event=font_fixed_contract status=failed case=",
                name,
                " got=",
                got,
                " want=",
                want
            )
        else
            ()
in
    miss
end

implement main0() = let
    val errors =
        expect("mulfix 0 0", ft_mulfix{2147483648,2147483648,70368744177664}(0LL, 0LL), 0LL)
            + expect("mulfix 1 1", ft_mulfix{2147483648,2147483648,70368744177664}(1LL, 1LL), 0LL)
            + expect(
                "mulfix 65536 65536",
                ft_mulfix{2147483648,2147483648,70368744177664}(65536LL, 65536LL),
                65536LL
            )
            + expect(
                "mulfix 32768 1",
                ft_mulfix{2147483648,2147483648,70368744177664}(32768LL, 1LL),
                1LL
            )
            + expect(
                "mulfix 32767 1",
                ft_mulfix{2147483648,2147483648,70368744177664}(32767LL, 1LL),
                0LL
            )
            + expect(
                "mulfix -32768 1",
                ft_mulfix{2147483648,2147483648,70368744177664}((0LL - 32768LL), 1LL),
                (0LL - 1LL)
            )
            + expect(
                "mulfix -32767 1",
                ft_mulfix{2147483648,2147483648,70368744177664}((0LL - 32767LL), 1LL),
                0LL
            )
            + expect(
                "mulfix -32769 1",
                ft_mulfix{2147483648,2147483648,70368744177664}((0LL - 32769LL), 1LL),
                (0LL - 1LL)
            )
            + expect(
                "mulfix 98304 1",
                ft_mulfix{2147483648,2147483648,70368744177664}(98304LL, 1LL),
                2LL
            )
            + expect(
                "mulfix -98304 1",
                ft_mulfix{2147483648,2147483648,70368744177664}((0LL - 98304LL), 1LL),
                (0LL - 2LL)
            )
            + expect(
                "mulfix 3 -5",
                ft_mulfix{2147483648,2147483648,70368744177664}(3LL, (0LL - 5LL)),
                0LL
            )
            + expect(
                "mulfix 600 83886",
                ft_mulfix{2147483648,2147483648,70368744177664}(600LL, 83886LL),
                768LL
            )
            + expect(
                "mulfix -123456 26624",
                ft_mulfix{2147483648,2147483648,70368744177664}((0LL - 123456LL), 26624LL),
                (0LL - 50154LL)
            )
            + expect(
                "mulfix 2147483647 2147483647",
                ft_mulfix{2147483648,2147483648,70368744177664}(2147483647LL, 2147483647LL),
                70368744112128LL
            )
            + expect(
                "mulfix -2147483648 2147483647",
                ft_mulfix{2147483648,2147483648,70368744177664}((0LL - 2147483648LL), 2147483647LL),
                (0LL - 70368744144896LL)
            )
            + expect(
                "mulfix -2147483648 -2147483648",
                ft_mulfix{2147483648,2147483648,70368744177664}(
                    (0LL - 2147483648LL),
                    (0LL - 2147483648LL)
                ),
                70368744177664LL
            )
            + expect(
                "mulfix 65536 -32768",
                ft_mulfix{2147483648,2147483648,70368744177664}(65536LL, (0LL - 32768LL)),
                (0LL - 32768LL)
            )
            + expect(
                "divfix 1280 1000",
                ft_divfix{2147483648,2147483648,140739635838976}(1280LL, 1000LL),
                83886LL
            )
            + expect(
                "divfix 1 3",
                ft_divfix{2147483648,2147483648,140739635838976}(1LL, 3LL),
                21845LL
            )
            + expect(
                "divfix -1 3",
                ft_divfix{2147483648,2147483648,140739635838976}((0LL - 1LL), 3LL),
                (0LL - 21845LL)
            )
            + expect(
                "divfix 5 0",
                ft_divfix{2147483648,2147483648,140739635838976}(5LL, 0LL),
                2147483647LL
            )
            + expect(
                "divfix -5 0",
                ft_divfix{2147483648,2147483648,140739635838976}((0LL - 5LL), 0LL),
                (0LL - 2147483647LL)
            )
            + expect(
                "divfix 7 -2",
                ft_divfix{2147483648,2147483648,140739635838976}(7LL, (0LL - 2LL)),
                (0LL - 229376LL)
            )
            + expect(
                "divfix -7 -2",
                ft_divfix{2147483648,2147483648,140739635838976}((0LL - 7LL), (0LL - 2LL)),
                229376LL
            )
            + expect("divfix 0 5", ft_divfix{2147483648,2147483648,140739635838976}(0LL, 5LL), 0LL)
            + expect(
                "divfix 6144 1",
                ft_divfix{2147483648,2147483648,140739635838976}(6144LL, 1LL),
                402653184LL
            )
            + expect(
                "divfix 5120 16384",
                ft_divfix{2147483648,2147483648,140739635838976}(5120LL, 16384LL),
                20480LL
            )
            + expect(
                "divfix -2147483647 1",
                ft_divfix{2147483648,2147483648,140739635838976}((0LL - 2147483647LL), 1LL),
                (0LL - 140737488289792LL)
            )
            + expect(
                "muldiv 3 4 5",
                ft_muldiv{1073741824,1073741824,1073741824,1152921505680588800}(3LL, 4LL, 5LL),
                2LL
            )
            + expect(
                "muldiv -3 4 5",
                ft_muldiv{1073741824,1073741824,1073741824,1152921505680588800}(
                    (0LL - 3LL),
                    4LL,
                    5LL
                ),
                (0LL - 2LL)
            )
            + expect(
                "muldiv 3 4 -5",
                ft_muldiv{1073741824,1073741824,1073741824,1152921505680588800}(
                    3LL,
                    4LL,
                    (0LL - 5LL)
                ),
                (0LL - 2LL)
            )
            + expect(
                "muldiv 1 1 2",
                ft_muldiv{1073741824,1073741824,1073741824,1152921505680588800}(1LL, 1LL, 2LL),
                1LL
            )
            + expect(
                "muldiv 1 1 3",
                ft_muldiv{1073741824,1073741824,1073741824,1152921505680588800}(1LL, 1LL, 3LL),
                0LL
            )
            + expect(
                "muldiv 5 6 0",
                ft_muldiv{1073741824,1073741824,1073741824,1152921505680588800}(5LL, 6LL, 0LL),
                2147483647LL
            )
            + expect(
                "muldiv -5 6 0",
                ft_muldiv{1073741824,1073741824,1073741824,1152921505680588800}(
                    (0LL - 5LL),
                    6LL,
                    0LL
                ),
                (0LL - 2147483647LL)
            )
            + expect(
                "muldiv 0 6 0",
                ft_muldiv{1073741824,1073741824,1073741824,1152921505680588800}(0LL, 6LL, 0LL),
                2147483647LL
            )
            + expect(
                "muldiv -65536 4096 4097",
                ft_muldiv{1073741824,1073741824,1073741824,1152921505680588800}(
                    (0LL - 65536LL),
                    4096LL,
                    4097LL
                ),
                (0LL - 65520LL)
            )
            + expect(
                "muldiv 1073741824 1073741824 3",
                ft_muldiv{1073741824,1073741824,1073741824,1152921505680588800}(
                    1073741824LL,
                    1073741824LL,
                    3LL
                ),
                384307168202282325LL
            )
            + expect(
                "muldiv -7 -9 4",
                ft_muldiv{1073741824,1073741824,1073741824,1152921505680588800}(
                    (0LL - 7LL),
                    (0LL - 9LL),
                    4LL
                ),
                16LL
            )
            + expect_int("floor 0", ft_pix_floor(0), 0)
            + expect_int("ceil 0", ft_pix_ceil(0), 0)
            + expect_int("round 0", ft_pix_round(0), 0)
            + expect_int("floor 1", ft_pix_floor(1), 0)
            + expect_int("ceil 1", ft_pix_ceil(1), 1)
            + expect_int("round 1", ft_pix_round(1), 0)
            + expect_int("floor 63", ft_pix_floor(63), 0)
            + expect_int("ceil 63", ft_pix_ceil(63), 1)
            + expect_int("round 63", ft_pix_round(63), 1)
            + expect_int("floor 64", ft_pix_floor(64), 1)
            + expect_int("ceil 64", ft_pix_ceil(64), 1)
            + expect_int("round 64", ft_pix_round(64), 1)
            + expect_int("floor 65", ft_pix_floor(65), 1)
            + expect_int("ceil 65", ft_pix_ceil(65), 2)
            + expect_int("round 65", ft_pix_round(65), 1)
            + expect_int("floor -1", ft_pix_floor((0 - 1)), (0 - 1))
            + expect_int("ceil -1", ft_pix_ceil((0 - 1)), 0)
            + expect_int("round -1", ft_pix_round((0 - 1)), 0)
            + expect_int("floor -63", ft_pix_floor((0 - 63)), (0 - 1))
            + expect_int("ceil -63", ft_pix_ceil((0 - 63)), 0)
            + expect_int("round -63", ft_pix_round((0 - 63)), (0 - 1))
            + expect_int("floor -64", ft_pix_floor((0 - 64)), (0 - 1))
            + expect_int("ceil -64", ft_pix_ceil((0 - 64)), (0 - 1))
            + expect_int("round -64", ft_pix_round((0 - 64)), (0 - 1))
            + expect_int("floor -65", ft_pix_floor((0 - 65)), (0 - 2))
            + expect_int("ceil -65", ft_pix_ceil((0 - 65)), (0 - 1))
            + expect_int("round -65", ft_pix_round((0 - 65)), (0 - 1))
            + expect_int("floor -1073741824", ft_pix_floor((0 - 1073741824)), (0 - 16777216))
            + expect_int("ceil -1073741824", ft_pix_ceil((0 - 1073741824)), (0 - 16777216))
            + expect_int("round -1073741824", ft_pix_round((0 - 1073741824)), (0 - 16777216))
            + expect_int("floor 1073741824", ft_pix_floor(1073741824), 16777216)
            + expect_int("ceil 1073741824", ft_pix_ceil(1073741824), 16777216)
            + expect_int("round 1073741824", ft_pix_round(1073741824), 16777216)
            + expect_int("floor 32", ft_pix_floor(32), 0)
            + expect_int("ceil 32", ft_pix_ceil(32), 1)
            + expect_int("round 32", ft_pix_round(32), 1)
            + expect_int("floor -32", ft_pix_floor((0 - 32)), (0 - 1))
            + expect_int("ceil -32", ft_pix_ceil((0 - 32)), 0)
            + expect_int("round -32", ft_pix_round((0 - 32)), 0)
            + expect_int("floor 31", ft_pix_floor(31), 0)
            + expect_int("ceil 31", ft_pix_ceil(31), 1)
            + expect_int("round 31", ft_pix_round(31), 0)
            + expect_int("floor -33", ft_pix_floor((0 - 33)), (0 - 1))
            + expect_int("ceil -33", ft_pix_ceil((0 - 33)), 0)
            + expect_int("round -33", ft_pix_round((0 - 33)), (0 - 1))
            + expect_int(
                "floor_div -2147483648 64",
                ft_floor_div(((0 - 2147483647) - 1), 64),
                (0 - 33554432)
            )
            + expect_int("floor_div 2147483647 256", ft_floor_div(2147483647, 256), 8388607)
            + expect_int("floor_div -257 256", ft_floor_div((0 - 257), 256), (0 - 2))
            + expect_int("floor_div -256 256", ft_floor_div((0 - 256), 256), (0 - 1))
            + expect_int("floor_div -1 256", ft_floor_div((0 - 1), 256), (0 - 1))
            + expect_int("floor_div 255 256", ft_floor_div(255, 256), 0)
            + expect_int("floor_div -1 1", ft_floor_div((0 - 1), 1), (0 - 1))
            + expect_int("floor_div 7 1", ft_floor_div(7, 1), 7)
            + expect(
                "mul -2097152 4294967296",
                fx_mul{2097152,4294967296}((0LL - 2097152LL), 4294967296LL),
                (0LL - 9007199254740992LL)
            )
            + expect("mul 65536 65536", fx_mul{65536,65536}(65536LL, 65536LL), 4294967296LL)
            + expect("sqrt 1", ft_sqrt_fixed(1LL), 256LL)
            + expect("sqrt 2", ft_sqrt_fixed(2LL), 362LL)
            + expect("sqrt 3", ft_sqrt_fixed(3LL), 443LL)
            + expect("sqrt 65535", ft_sqrt_fixed(65535LL), 65535LL)
            + expect("sqrt 65536", ft_sqrt_fixed(65536LL), 65536LL)
            + expect("sqrt 65537", ft_sqrt_fixed(65537LL), 65536LL)
            + expect("sqrt 98304", ft_sqrt_fixed(98304LL), 80265LL)
            + expect("sqrt 131072", ft_sqrt_fixed(131072LL), 92682LL)
            + expect("sqrt 1000000", ft_sqrt_fixed(1000000LL), 256000LL)
            + expect("sqrt 16777216", ft_sqrt_fixed(16777216LL), 1048576LL)
            + expect("sqrt 2147483647", ft_sqrt_fixed(2147483647LL), 11863283LL)
            + expect_int("hypot 65536 0", ft_hypot(65536, 0), 65536)
            + expect_int("hypot 0 -32768", ft_hypot(0, ~32768), 32768)
            + expect_int("hypot 65536 65536", ft_hypot(65536, 65536), 92682)
            + expect_int("hypot 46340 46340", ft_hypot(46340, 46340), 65535)
            + expect_int("hypot 46340 -46340", ft_hypot(46340, ~46340), 65535)
            + expect_int("hypot -46340 46340", ft_hypot(~46340, 46340), 65535)
            + expect_int("hypot -46340 -46340", ft_hypot(~46340, ~46340), 65535)
            + expect_int("hypot 56756 32768", ft_hypot(56756, 32768), 65536)
            + expect_int("hypot 32768 -56756", ft_hypot(32768, ~56756), 65536)
            + expect_int("hypot 4 4", ft_hypot(4, 4), 6)
            + expect_int("hypot 4 -131072", ft_hypot(4, ~131072), 131072)
            + expect_int("hypot -131072 131068", ft_hypot(~131072, 131068), 185361)
            + expect_int("hypot -131072 -131072", ft_hypot(~131072, ~131072), 185364)
            + expect_int("hypot -65536 4", ft_hypot(~65536, 4), 65536)
            + expect_int("hypot 12 -8", ft_hypot(12, ~8), 14)
            + expect_int("hypot 100000 17320", ft_hypot(100000, 17320), 101489)
            + expect_int("hypot -17320 -100000", ft_hypot(~17320, ~100000), 101489)
            + expect_int("hypot 60000 60004", ft_hypot(60000, 60004), 84856)
in
    println!("event=font_fixed_contracts errors=", errors)
end
