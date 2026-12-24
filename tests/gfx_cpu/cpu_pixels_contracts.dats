(* What the processor paints (src/gfx_cpu), pixel by pixel, against values worked out by hand or by the
   formula of the graphics card's program. No window. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"
staload "airlock.sats"
staload "mem.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "gfx_cpu/cpu_ink.sats"
staload "gfx_cpu/cpu_bands.sats"
staload "gfx_cpu/frame_out.sats"
#include "gfx_cpu/frame_checks.hats"

macdef GROUND = 0xFF151515u
macdef RED = 0xFF0000FFu
macdef RED_PIXEL = 0xFFFF0000u
macdef GREEN = 0x00FF00FFu
macdef GREEN_PIXEL = 0xFF00FF00u
macdef WHITE = 0xFFFFFFFFu

(* ---- Rectangles, edges and clips ---- *)

fn case_ground(r: !Rend): Missed = let
    val () = rend_begin(r, 64, 40)
    val () = rend_flush(r)
in
    check_pixel("ground_first", r, 0, 0, GROUND)
        + check_pixel("ground_last", r, 63, 39, GROUND)
        + check_pixel("beside", r, 64, 0, 0u)
        + check("ground_all_bands", changed_bands(r) = 7u)
end

fn case_rect(r: !Rend): Missed = let
    val () = rend_begin(r, 64, 40)
    val () = rend_rect(r, 5, 6, 7, 3, RED)
    (* a negative extent is the rectangle on the other side *)
    val () = rend_rect(r, 30, 20, ~4, ~2, GREEN)
    val () = rend_rect(r, 40, 10, 0, 5, RED)
    val () = rend_rect(r, 40, 10, 5, 0, RED)
in
    check_pixel("rect_first", r, 5, 6, RED_PIXEL)
        + check_pixel("rect_last", r, 11, 8, RED_PIXEL)
        + check_pixel("rect_left", r, 4, 6, GROUND)
        + check_pixel("rect_right", r, 12, 8, GROUND)
        + check_pixel("rect_above", r, 5, 5, GROUND)
        + check_pixel("rect_below", r, 11, 9, GROUND)
        + check_pixel("mirrored_first", r, 26, 18, GREEN_PIXEL)
        + check_pixel("mirrored_last", r, 29, 19, GREEN_PIXEL)
        + check_pixel("mirrored_right", r, 30, 20, GROUND)
        + check_pixel("mirrored_left", r, 25, 18, GROUND)
        + check_pixel("no_width", r, 40, 12, GROUND)
        + check_pixel("no_height", r, 42, 10, GROUND)
end

(* Edges far beyond the window and past what an int holds. *)
fn case_far(r: !Rend): Missed = let
    val () = rend_begin(r, 64, 40)
    val () = rend_rect(r, ~2113929216, ~2113929216, 1073741824, 1073741824, RED)
    val () = rend_rect(r, 2113929216, 2147483647, 1073741824, 1073741824, RED)
    val () = rend_rect(r, 10, ~1073741820, 5, 1073741824, GREEN)
    val () = rend_rect(r, 60, 30, 1073741824, 1073741824, RED)
    val () = rend_rrect_ex(
        r,
        ~2113929216,
        ~2113929216,
        1073741824,
        1073741824,
        1073741824,
        0,
        9,
        1,
        RED,
        RED,
        1073741824,
        GREEN,
        1073741824
    )
in
    check_pixel("far_untouched", r, 0, 0, GROUND)
        + check_pixel("far_top", r, 10, 3, GREEN_PIXEL)
        + check_pixel("far_top_end", r, 10, 4, GROUND)
        + check_pixel("far_corner", r, 63, 39, RED_PIXEL)
        + check_pixel("far_corner_edge", r, 59, 30, GROUND)
end

fn quad(r: !Rend, x: double, y: double, w: double, h: double, c: uint): void =
    rend_quad_pixels(r, tex_none(), ShadeSolid(), x, y, w, h, 0.0, 0.0, 1.0, 1.0, c)

(* A pixel belongs to the quad its centre is in: 10.5 is the centre of pixel 10, at the first edge of
   the second quad. A row whose centre is on an edge is the upper quad's, as OpenGL has it: its rows
   count from the bottom. Half of white over the ground is (255 * 128 + 21 * 127) / 255 = 138.4. *)
fn case_shared_edge(r: !Rend): Missed = let
    val once = 0xFF8A8A8Au
    val () = rend_begin(r, 64, 40)
    val () = quad(r, 4.0, 4.0, 6.5, 4.0, 0xFFFFFF80u)
    val () = quad(r, 10.5, 4.0, 5.25, 4.0, 0xFFFFFF80u)
    val () = quad(r, 4.0, 8.0, 6.5, 2.4, 0xFFFFFF80u)
    val () = quad(r, 30.0, 20.5, 4.0, 4.0, 0xFFFFFF80u)
    val () = quad(r, 30.0, 24.5, 4.0, 4.0, 0xFFFFFF80u)
in
    check_pixel("edge_before", r, 3, 4, GROUND)
        + check_pixel("edge_first", r, 4, 4, once)
        + check_pixel("edge_left_of", r, 9, 4, once)
        + check_pixel("edge_at", r, 10, 4, once)
        + check_pixel("edge_right_of", r, 11, 4, once)
        + check_pixel("edge_last", r, 15, 4, once)
        + check_pixel("edge_after", r, 16, 4, GROUND)
        + check_pixel("edge_row_shared", r, 5, 8, once)
        + check_pixel("edge_row_last", r, 5, 9, once)
        + check_pixel("edge_row_after", r, 5, 10, GROUND)
        + check_pixel("edge_row_on_top", r, 31, 20, GROUND)
        + check_pixel("edge_row_first", r, 31, 21, once)
        + check_pixel("edge_row_on_shared", r, 31, 24, once)
        + check_pixel("edge_row_below_shared", r, 31, 25, once)
        + check_pixel("edge_row_on_bottom", r, 31, 28, once)
        + check_pixel("edge_row_under", r, 31, 29, GROUND)
end

(* Numbers no pixel has. *)
fn case_no_number(r: !Rend): Missed = let
    val zero = 0.0
    val nan = zero / zero
    val endless = 1.0 / zero
    val () = rend_begin(r, 64, 40)
    val () = quad(r, nan, 4.0, 5.0, 5.0, RED)
    val () = quad(r, 4.0, 4.0, 5.0, nan, RED)
    val () = quad(r, 4.0, nan, nan, 5.0, RED)
    val () = quad(r, ~endless, 20.0, 5.0, 5.0, RED)
    val () = quad(r, 50.0, 20.0, endless, 1.0, GREEN)
    val () = quad(r, 1.0e300, 1.0e300, 1.0e300, 1.0e300, RED)
    val () = quad(r, ~1.0e30, 30.0, 2.0e30, 1.0, RED)
in
    check_pixel("nan_x", r, 5, 5, GROUND)
        + check_pixel("endless_left", r, 0, 21, GROUND)
        + check_pixel("endless_right", r, 63, 20, GREEN_PIXEL)
        + check_pixel("endless_right_first", r, 49, 20, GROUND)
        + check_pixel("huge_left", r, 0, 30, RED_PIXEL)
        + check_pixel("huge_right", r, 63, 30, RED_PIXEL)
        + check_pixel("huge_below", r, 0, 31, GROUND)
end

fn case_clip(r: !Rend): Missed = let
    val () = rend_begin(r, 64, 40)
    val (outer | whole) = rend_clip_push(r, 10, 10, 20, 20)
    val (inner | parent) = rend_clip_push(r, 25, 5, 30, 8)
    val () = rend_rect(r, 0, 0, 64, 40, RED)
    val () = rend_clip_pop(inner | r, parent)
    val () = rend_rect(r, 0, 28, 64, 12, GREEN)
    (* a clip beside its parent leaves nothing *)
    val (none | parent) = rend_clip_push(r, 40, 0, 10, 40)
    val () = rend_rect(r, 0, 0, 64, 40, WHITE)
    val () = rend_clip_pop(none | r, parent)
    val () = rend_clip_pop(outer | r, whole)
    val () = rend_rect(r, 0, 39, 1, 1, RED)
in
    check_pixel("clip_inner_first", r, 25, 10, RED_PIXEL)
        + check_pixel("clip_inner_last", r, 29, 12, RED_PIXEL)
        + check_pixel("clip_inner_left", r, 24, 10, GROUND)
        + check_pixel("clip_inner_right", r, 30, 10, GROUND)
        + check_pixel("clip_inner_above", r, 25, 9, GROUND)
        + check_pixel("clip_inner_below", r, 25, 13, GROUND)
        + check_pixel("clip_outer_first", r, 10, 28, GREEN_PIXEL)
        + check_pixel("clip_outer_last", r, 29, 29, GREEN_PIXEL)
        + check_pixel("clip_outer_below", r, 10, 30, GROUND)
        + check_pixel("clip_outer_right", r, 30, 29, GROUND)
        + check_pixel("clip_none", r, 45, 20, GROUND)
        + check_pixel("clip_gone", r, 0, 39, RED_PIXEL)
end

(* ---- Blending ---- *)

(* over * a / 255 + below * (255 - a) / 255, to the nearest. *)
fn level_laid(over: uint, below: uint, a: uint): uint =
    (over * a + below * (255u - a) + 127u) / 255u

fn pixel_laid(over: Pixel, below: Pixel, a: uint): Pixel =
    level_laid(over land 255u, below land 255u, a) lor (level_laid(
        (over >> 8) land 255u,
        (below >> 8) land 255u,
        a
    ) << 8) lor (level_laid(
        (over >> 16) land 255u,
        (below >> 16) land 255u,
        a
    ) << 16) lor 0xFF000000u

fn color_of(p: Pixel, a: uint): uint = (p << 8) lor a

(* Every alpha over a ground of its own: 256 columns, two colours and two grounds. *)
fun alphas{a:nat | a <= 256} .<256-a>. (r: !Rend, a: int(a)): void =
    if a < 256 then let
        val v = g0int2uint_int_uint(a)
        val () = rend_rect(r, a, 0, 1, 8, color_of(0x0012FE80u, v))
        val () = rend_rect(r, a, 8, 1, 8, color_of(0x00FF0061u, v))
    in
        alphas(r, a + 1)
    end else
        ()

fun alphas_check{a:nat | a <= 256} .<256-a>. (
    r: !Rend,
    a: int(a),
    missed: natLte(2 * a)
): natLte(512) =
    if a < 256 then let
        val v = g0int2uint_int_uint(a)
        val one = pixel_laid(0x0012FE80u, 0x00102030u, v)
        val two = pixel_laid(0x00FF0061u, 0x00FFFFFFu, v)
        val missed =
            missed
                + (check_pixel("alpha_dark", r, a, 3, one)
                    + check_pixel("alpha_light", r, a, 12, two))
    in
        alphas_check(r, a + 1, missed)
    end else
        missed

fn case_alpha(r: !Rend): Missed = let
    val () = rend_begin(r, 256, 16)
    val () = rend_rect(r, 0, 0, 256, 8, 0x102030FFu)
    val () = rend_rect(r, 0, 8, 256, 8, WHITE)
    val () = alphas(r, 0)
in
    alphas_check(r, 0, 0)
end

(* The colour of a row is that of its middle: (y + 1/2) / 4 of the way. *)
fn case_gradient(r: !Rend): Missed = let
    val () = rend_begin(r, 32, 32)
    val () = rend_rect_grad(r, 2, 10, 20, 4, 0x000000FFu, 0x80FF40FFu)
in
    check_pixel("gradient_0", r, 2, 10, 0xFF102008u)
        + check_pixel("gradient_1", r, 9, 11, 0xFF306018u)
        + check_pixel("gradient_2", r, 9, 12, 0xFF509F28u)
        + check_pixel("gradient_3", r, 21, 13, 0xFF70DF38u)
        + check_pixel("gradient_above", r, 9, 9, GROUND)
        + check_pixel("gradient_below", r, 9, 14, GROUND)
end

(* ---- Textures ---- *)

(* Every texel of the tests' textures of 16 x 16 is another one: byte i is i * 37 + 13 and what is added
   to it, without its upper bits. *)
#define SIDE 16

fn texel_byte{i:nat | i < 256}(i: int(i), more: natLt(256)): natLt(256) = (i * 37 + 13 + more) % 256

fun texels_fill{n:nat | n <= 256}{i:nat | i <= n} .<n-i>. (
    b: !BufN(n),
    n: int(n),
    i: int(i),
    more: natLt(256)
): void =
    if i < n then let
        val () = bufn_set(b, i, texel_byte(i, more))
    in
        texels_fill(b, n, i + 1, more)
    end else
        ()

(* The w x h texels at (x, y) of the texture written with the bytes for that more. *)
fn texels_write{x,y:nat; w,h:pos | x + w <= SIDE; y + h <= SIDE}(
    r: !Rend,
    tex: Tex,
    x: int(x),
    y: int(y),
    w: int(w),
    h: int(h),
    more: natLt(256)
): void = let
    val b = bufn_make(256)
    val () = texels_fill(b, 256, 0, more)
    prval pf = mul_make{h - 1,SIDE}()
    prval () = mul_elim(pf)
    val () = rend_tex_sub_r8(pf | r, tex, x, y, w, h, b, SIDE, y * SIDE + x)
in
    bufn_free(b)
end

fn texture_make(r: !Rend): Tex = let
    val tex = rend_tex_r8(r, SIDE, SIDE)
    val () = texels_write(r, tex, 0, 0, SIDE, SIDE, 0)
in
    tex
end

fn n_held(v: int): natLt(SIDE) = let
    val v = int_word(v)
in
    if v < 0 then
        0
    else if v < SIDE then
        v
    else
        SIDE - 1
end

fn part(texels: Nat): double = n_i2d(texels) / 16.0

(* The w x h texels at (u, v) on as many pixels at (x, y). *)
fn glyph{u,v:nat; w,h:pos | u + w <= SIDE; v + h <= SIDE}(
    r: !Rend,
    tex: Tex,
    x: PxNat,
    y: PxNat,
    u: int(u),
    v: int(v),
    w: int(w),
    h: int(h),
    c: uint
): void = rend_quad(r, tex, ShadeAlpha(), x, y, w, h, part(u), part(v), part(u + w), part(v + h), c)

fn byte_word(v: natLt(256)): uint = g0int2uint_int_uint(v)

(* The texel (u, v), and the nearest one for a place beside the texture. *)
fn texel_at(u: int, v: int, more: natLt(256)): uint = let
    val u = n_held(u)
    val v = n_held(v)
in
    byte_word(texel_byte(v * SIDE + u, more))
end

(* A glyph's pixel: the colour laid over the ground through the texel. *)
fn case_glyph(r: !Rend): Missed = let
    val () = rend_begin(r, 64, 40)
    val tex = texture_make(r)
    val () = glyph(r, tex, 5, 6, 4, 2, 9, 11, RED)
    val () = glyph(r, tex, 30, 6, 1, 3, 15, 13, 0x40FF8080u)
    val (open_pf | whole) = rend_clip_push(r, 7, 20, 5, 4)
    val () = glyph(r, tex, 4, 18, 0, 0, 16, 16, RED)
    val () = rend_clip_pop(open_pf | r, whole)
    val wrong =
        box_against(
            "glyph",
            r,
            5,
            6,
            14,
            17,
            0u,
            lam (x, y) => pixel_laid(RED_PIXEL, GROUND, texel_at(x - 1, y - 4, 0))
        )
            + box_against(
                "glyph_thin",
                r,
                30,
                6,
                45,
                19,
                1u,
                lam (x, y) => pixel_laid(
                    0xFF40FF80u,
                    GROUND,
                    (texel_at(x - 29, y - 3, 0) * 128u + 127u) / 255u
                )
            )
            + box_against(
                "glyph_cut",
                r,
                7,
                20,
                12,
                24,
                0u,
                lam (x, y) => pixel_laid(RED_PIXEL, GROUND, texel_at(x - 4, y - 18, 0))
            )
            + box_against("glyph_beside", r, 4, 18, 7, 34, 0u, lam (_, _) => GROUND)
    val () = rend_tex_free(r, tex)
in
    wrong
end

(* ---- Linear filtering, against the same in floating point ---- *)

fn between(a: double, b: double, t: double): double = a + (b - a) * t

fn rounded(v: double): uint = g0int2uint_int_uint(n_d2i(v + 0.5))

typedef TexelAt = (int, int) -<cloref1> double

(* The value of a texture at the place (u, v), counted in texels from the first edge. *)
fn filtered(at: TexelAt, u: double, v: double): double = let
    val u = u - 0.5
    val v = v - 0.5
    val i = n_d2i(n_floor(u))
    val j = n_d2i(n_floor(v))
    val s = u - n_floor(u)
    val t = v - n_floor(v)
    val i1 = n_d2i(n_floor(u + 1.0))
    val j1 = n_d2i(n_floor(v + 1.0))
in
    between(between(at(i, j), at(i1, j), s), between(at(i, j1), at(i1, j1), s), t)
end

fn case_glyph_scaled(r: !Rend): Missed = let
    val () = rend_begin(r, 96, 64)
    val tex = texture_make(r)
    (* 16 texels over 40 x 24 pixels from (3.25, 5.5) on: the rows 6 .. 29 (case_shared_edge) *)
    val () =
        rend_quad_pixels(r, tex, ShadeAlpha(), 3.25, 5.5, 40.0, 24.0, 0.0, 0.0, 1.0, 1.0, WHITE)
    (* mirrored: the last texel first *)
    val () = rend_quad_pixels(r, tex, ShadeAlpha(), 50.0, 5.0, 16.0, 16.0, 1.0, 0.0, 0.0, 1.0, RED)
    (* one of its texels over many pixels *)
    val () = rend_quad_pixels(
        r,
        tex,
        ShadeAlpha(),
        50.0,
        30.0,
        20.0,
        20.0,
        part(3),
        part(4),
        part(4),
        part(5),
        WHITE
    )
    val at = lam (u: int, v: int): double =<cloref1> n_i2d(g0uint2int_uint_int(texel_at(u, v, 0)))
    val wrong =
        box_against(
            "glyph_scaled",
            r,
            3,
            6,
            43,
            30,
            2u,
            lam (x, y) => let
                    val a =
                        filtered(at, (n_i2d(x) + 0.5 - 3.25) * 0.4, (n_i2d(y) + 0.5 - 5.5) / 1.5)
                in
                    pixel_laid(0xFFFFFFFFu, GROUND, rounded(a))
                end
        )
            + box_against(
                "glyph_mirrored",
                r,
                50,
                5,
                66,
                21,
                2u,
                lam (x, y) => pixel_laid(RED_PIXEL, GROUND, texel_at(65 - x, y - 5, 0))
            )
            + box_against(
                "glyph_stretched",
                r,
                50,
                30,
                70,
                50,
                2u,
                lam (x, y) => let
                        val u = 3.0 + (n_i2d(x) + 0.5 - 50.0) / 20.0
                        val v = 4.0 + (n_i2d(y) + 0.5 - 30.0) / 20.0
                    in
                        pixel_laid(0xFFFFFFFFu, GROUND, rounded(filtered(at, u, v)))
                    end
            )
    val () = rend_tex_free(r, tex)
in
    wrong
end

(* ---- Pictures ---- *)

(* The channels of the pictures of the tests: 8 x 4 pixels, red, green, blue and alpha. *)
fn channel_at(u: int, v: int, channel: natLt(4)): uint = let
    val u = int_word(u)
    val v = int_word(v)
    val u = (if u < 0 then 0 else if u < 8 then u else 7): natLt(8)
    val v = (if v < 0 then 0 else if v < 4 then v else 3): natLt(4)
in
    byte_word(((v * 8 + u) * 29 + channel * 71) % 256)
end

fun picture_fill{i:nat | i <= 32} .<32-i>. (b: !BufN(128), i: int(i)): void =
    if i < 32 then let
        val u = i % 8
        val v = i / 8
        val word = channel_at(u, v, 0) lor (channel_at(u, v, 1) << 8) lor (channel_at(
            u,
            v,
            2
        ) << 16) lor (channel_at(u, v, 3) << 24)
        val () = bufn_set32(b, i, int_word(g0uint2int_uint_int(word)))
    in
        picture_fill(b, i + 1)
    end else
        ()

fn picture_make(r: !Rend): Tex = let
    val b = bufn_make(128)
    val () = picture_fill(b, 0)
    prval pf = mul_make{4,8}()
    val tex = rend_tex_rgba(pf | r, 8, 4, b)
    val () = bufn_free(b)
in
    tex
end

(* A picture's pixel at a place of it, times a colour, laid over the ground. *)
fn picture_pixel(u: double, v: double, tint: Pixel): Pixel = let
    fn channel(u: double, v: double, k: natLt(4), tint: uint): double =
        filtered(lam (i, j) => n_i2d(g0uint2int_uint_int(channel_at(i, j, k))), u, v)
            * n_i2d(g0uint2int_uint_int(tint land 255u))
            / 255.0

    val a = channel(u, v, 3, tint >> 24) / 255.0

    fn laid(over: double, below: uint, a: double): uint =
        rounded(over * a + n_i2d(g0uint2int_uint_int(below land 255u)) * (1.0 - a))
in
    0xFF000000u lor (laid(channel(u, v, 0, tint >> 16), GROUND >> 16, a) << 16) lor (laid(
        channel(u, v, 1, tint >> 8),
        GROUND >> 8,
        a
    ) << 8) lor laid(channel(u, v, 2, tint), GROUND, a)
end

fn case_picture(r: !Rend): Missed = let
    val () = rend_begin(r, 96, 64)
    val tex = picture_make(r)
    val () = rend_quad(r, tex, ShadeRgba(), 4, 3, 8, 4, 0.0, 0.0, 1.0, 1.0, WHITE)
    val () = rend_quad(r, tex, ShadeRgba(), 20, 3, 50, 30, 0.0, 0.0, 1.0, 1.0, WHITE)
    val () = rend_quad(r, tex, ShadeRgba(), 20, 40, 8, 4, 0.0, 0.0, 1.0, 1.0, 0xFF804080u)
    val () = rend_quad(r, tex, ShadeRgba(), 40, 40, 5, 3, 0.0, 0.0, 1.0, 1.0, WHITE)
    (* no texture: opaque black by the colour's alpha *)
    val () = rend_quad(r, tex_none(), ShadeRgba(), 60, 40, 4, 4, 0.0, 0.0, 1.0, 1.0, 0xFFFFFF80u)
    val () = rend_quad(r, tex_none(), ShadeAlpha(), 70, 40, 4, 4, 0.0, 0.0, 1.0, 1.0, WHITE)
    val wrong =
        box_against(
            "picture",
            r,
            4,
            3,
            12,
            7,
            1u,
            lam (x, y) => picture_pixel(n_i2d(x) - 3.5, n_i2d(y) - 2.5, 0xFFFFFFFFu)
        )
            + box_against(
                "picture_scaled",
                r,
                20,
                3,
                70,
                33,
                2u,
                lam (x, y) => picture_pixel(
                    (n_i2d(x) - 19.5) * 0.16,
                    (n_i2d(y) - 2.5) / 7.5,
                    0xFFFFFFFFu
                )
            )
            + box_against(
                "picture_tinted",
                r,
                20,
                40,
                28,
                44,
                1u,
                lam (x, y) => picture_pixel(n_i2d(x) - 19.5, n_i2d(y) - 39.5, 0x80FF8040u)
            )
            + box_against(
                "picture_smaller",
                r,
                40,
                40,
                45,
                43,
                2u,
                lam (x, y) => picture_pixel(
                    (n_i2d(x) - 39.5) * 1.6,
                    (n_i2d(y) - 39.5) * 4.0 / 3.0,
                    0xFFFFFFFFu
                )
            )
            + check_pixel("no_picture", r, 60, 40, 0xFF0A0A0Au)
            + check_pixel("no_glyph", r, 70, 40, GROUND)
    val () = rend_tex_free(r, tex)
in
    wrong
end

(* ---- Texels that change within a frame ---- *)

fn case_atlas(r: !Rend): Missed = let
    val () = rend_begin(r, 96, 40)
    val tex = rend_tex_r8(r, SIDE, SIDE)
    (* a new box beside those drawn: no flush, as the font atlas does *)
    val () = texels_write(r, tex, 0, 0, 6, 6, 0)
    val () = glyph(r, tex, 2, 2, 0, 0, 6, 6, RED)
    val () = texels_write(r, tex, 8, 0, 6, 6, 40)
    val () = glyph(r, tex, 12, 2, 8, 0, 6, 6, RED)
    (* the atlas starts over: what waits is painted first *)
    val () = rend_flush(r)
    val () = texels_write(r, tex, 0, 0, 6, 6, 90)
    val () = glyph(r, tex, 22, 2, 0, 0, 6, 6, RED)
    val () = rend_rect(r, 2, 6, 40, 1, GREEN)
    (* a new texture takes the place of one the frame still draws from *)
    val next = texture_make(r)
    val () = rend_tex_free(r, tex)
    val () = glyph(r, next, 32, 2, 0, 0, 6, 6, RED)

    (* the green line lies over the first three and under the last one *)
    fn wanted(u: int, y: PxNat, more: natLt(256)): Pixel =
        if y = 6 then
            GREEN_PIXEL
        else
            pixel_laid(RED_PIXEL, GROUND, texel_at(u, y - 2, more))

    fn wanted_over(u: int, y: PxNat): Pixel =
        pixel_laid(RED_PIXEL, if y = 6 then GREEN_PIXEL else GROUND, texel_at(u, y - 2, 0))

    val wrong =
        box_against("atlas_before", r, 2, 2, 8, 8, 0u, lam (x, y) => wanted(x - 2, y, 0))
            + box_against("atlas_beside", r, 12, 2, 18, 8, 0u, lam (x, y) => wanted(x - 4, y, 40))
            + box_against("atlas_over", r, 22, 2, 28, 8, 0u, lam (x, y) => wanted(x - 22, y, 90))
            + box_against("atlas_next", r, 32, 2, 38, 8, 0u, lam (x, y) => wanted_over(x - 32, y))
            + check("atlas_all_bands", changed_bands(r) = 7u)
    val () = rend_tex_free(r, next)
in
    wrong
end

(* ---- Round rectangles, against the formula of the graphics card's program ---- *)

fn lesser(a: double, b: double): double = if a < b then a else b

fn greater(a: double, b: double): double = if a > b then a else b

fun root_steps{n:nat} .<n>. (v: double, guess: double, n: int(n)): double =
    if n > 0 then
        root_steps(v, 0.5 * (guess + v / guess), n - 1)
    else
        guess

fn root(v: double): double =
    if v <= 0.0 then
        0.0
    else
        root_steps(v, v + 1.0, 60)

fn smooth(a: double, b: double, v: double): double = let
    val t = lesser(greater((v - a) / (b - a), 0.0), 1.0)
in
    t * t * (3.0 - 2.0 * t)
end

typedef Round = @{
    x = natLte(100),
    y = natLte(100),
    w = natLte(100),
    h = natLte(100),
    top_left = natLte(100),
    top_right = natLte(100),
    bottom_right = natLte(100),
    bottom_left = natLte(100),
    top = Pixel,
    bottom = Pixel,
    border = natLte(100),
    line = Pixel,
    softness = natLte(100)
}

fn share(p: Pixel, shift: natLt(32)): double =
    n_i2d(g0uint2int_uint_int((p >> shift) land 255u)) / 255.0

fn round_distance(k: Round, x: PxNat, y: PxNat): double = let
    val half_w = 0.5 * n_i2d(k.w)
    val half_h = 0.5 * n_i2d(k.h)
    val px = n_i2d(x) + 0.5 - n_i2d(k.x) - half_w
    val py = n_i2d(y) + 0.5 - n_i2d(k.y) - half_h
    val left = px < 0.0
    val upper = (
        if left then
            n_i2d(k.top_left)
        else
            n_i2d(k.top_right)
    ): double
    val lower = (
        if left then
            n_i2d(k.bottom_left)
        else
            n_i2d(k.bottom_right)
    ): double
    val asked = (if py < 0.0 then upper else lower): double
    val radius = lesser(asked, lesser(half_w, half_h))
    val qx = greater(px, ~px) - half_w + radius
    val qy = greater(py, ~py) - half_h + radius
    val ox = greater(qx, 0.0)
    val oy = greater(qy, 0.0)
in
    root(ox * ox + oy * oy) + lesser(greater(qx, qy), 0.0) - radius
end

(* The shape's pixel over an opaque one. *)
fn round_pixel(k: Round, x: PxNat, y: PxNat, below: Pixel): Pixel = let
    val distance = round_distance(k, x, y)
    val soft = n_i2d(k.softness)
    val rim = (if k.softness > 1 then soft else 0.0): double
    val gone = (
        if k.softness > 1 then
            smooth(~0.5 * soft, soft, distance)
        else
            smooth(~0.5, 0.5, distance)
    ): double
    val faded = 1.0 - gone
    val border = n_i2d(k.border)
    val inside = (
        if k.border > 0 then
            smooth(~border - 0.5, ~border + 0.5, distance)
        else
            0.0
    ): double
    val line_share = inside * share(k.line, 24)
    val t = (n_i2d(y) + 0.5 - n_i2d(k.y) + rim) / (n_i2d(k.h) + 2.0 * rim)
    val alpha = between(share(k.top, 24), share(k.bottom, 24), t)
    val out_alpha = line_share + alpha * (1.0 - line_share)

    fn laid(
        k: Round,
        shift: natLt(32),
        t: double,
        line_share: double,
        alpha: double,
        faded: double,
        out_alpha: double,
        below: Pixel
    ): uint = let
        val color = between(share(k.top, shift), share(k.bottom, shift), t)
        val over = share(k.line, shift) * line_share + color * alpha * (1.0 - line_share)
    in
        rounded(255.0 * (over * faded + share(below, shift) * (1.0 - out_alpha * faded)))
    end
in
    0xFF000000u lor (laid(k, 16, t, line_share, alpha, faded, out_alpha, below) << 16) lor (laid(
        k,
        8,
        t,
        line_share,
        alpha,
        faded,
        out_alpha,
        below
    ) << 8) lor laid(k, 0, t, line_share, alpha, faded, out_alpha, below)
end

fn case_round_of(r: !Rend, what: string, k: Round): WrongPixels = let
    fn color(p: Pixel): uint = (p << 8) lor (p >> 24)

    val () = rend_begin(r, 128, 128)
    val () = rend_rrect_ex(
        r,
        k.x,
        k.y,
        k.w,
        k.h,
        k.top_left,
        k.top_right,
        k.bottom_right,
        k.bottom_left,
        color(k.top),
        color(k.bottom),
        k.border,
        color(k.line),
        k.softness
    )
    val rim = (if k.softness > 1 then k.softness else 0): natLte(100)
    val x0 = max(0, k.x - rim)
    val y0 = max(0, k.y - rim)
    val x1 = k.x + k.w + rim
    val y1 = k.y + k.h + rim
in
    box_against(
        what,
        r,
        0,
        0,
        128,
        128,
        1u,
        lam (x, y) =>
            if x < x0 orelse y < y0 orelse x >= x1 orelse y >= y1 then
                GROUND
            else
                round_pixel(k, x, y, GROUND)
    )
end

fn round_of
    {x,y,w,h,r,b,s:nat | x <= 100; y <= 100; w <= 100; h <= 100; r <= 100; b <= 100; s <= 100}
(
    x: int(x),
    y: int(y),
    w: int(w),
    h: int(h),
    r: int(r),
    color: Pixel,
    b: int(b),
    line: Pixel,
    s: int(s)
): Round =
    @{
        x = x,
        y = y,
        w = w,
        h = h,
        top_left = r,
        top_right = r,
        bottom_right = r,
        bottom_left = r,
        top = color,
        bottom = color,
        border = b,
        line = line,
        softness = s
    }

fn case_round(r: !Rend): Missed = let
    val white = 0xFFFFFFFFu
    val blue = 0xFF3060C0u
    val several = @{
        x = 20,
        y = 24,
        w = 81,
        h = 57,
        top_left = 0,
        top_right = 9,
        bottom_right = 30,
        bottom_left = 100,
        top = 0xC0FF4020u,
        bottom = 0x4020FF80u,
        border = 3,
        line = 0x90FFFFFFu,
        softness = 1
    }: Round
in
    case_round_of(r, "round_plain", round_of(10, 10, 60, 40, 8, white, 0, 0u, 1))
        + case_round_of(r, "round_square", round_of(10, 10, 61, 41, 0, white, 0, 0u, 1))
        + case_round_of(r, "round_circle", round_of(30, 30, 51, 51, 100, blue, 0, 0u, 0))
        + case_round_of(r, "round_border", round_of(10, 10, 60, 40, 8, blue, 1, white, 1))
        + case_round_of(r, "round_thick", round_of(10, 10, 60, 40, 12, blue, 15, white, 1))
        + case_round_of(r, "round_only_line", round_of(10, 10, 60, 40, 8, 0x00FFFFFFu, 2, white, 1))
        + case_round_of(r, "round_shadow", round_of(30, 30, 60, 50, 10, 0x80000000u, 0, 0u, 24))
        + case_round_of(
            r,
            "round_shadow_line",
            round_of(40, 40, 30, 30, 6, 0x80FFFFFFu, 2, blue, 8)
        )
        + case_round_of(r, "round_thin", round_of(10, 10, 3, 60, 2, white, 0, 0u, 1))
        + case_round_of(r, "round_one", round_of(10, 10, 1, 1, 5, white, 1, blue, 1))
        + case_round_of(r, "round_cut", round_of(100, 100, 100, 100, 40, blue, 2, white, 1))
        + case_round_of(r, "round_several", several)
end

(* ---- Blurs ---- *)

(* Level of a mean over 81 pixels of an opaque frame, each held inside it. *)
fun taps_sum{n:nat | n <= 81} .<81-n>. (
    at: PixelAt,
    x: PxNat,
    y: PxNat,
    radius: natLte(16),
    w: PxPos,
    h: PxPos,
    shift: natLt(32),
    n: int(n),
    sum: uint
): uint =
    if n < 81 then let
        val (_ | right) = arith_mul_bounded{4,16}(n % 9 - 4, radius)
        val (_ | down) = arith_mul_bounded{4,16}(n / 9 - 4, radius)
        val u = max(0, min(w - 1, x + right))
        val v = max(0, min(h - 1, y + down))
    in
        taps_sum(at, x, y, radius, w, h, shift, n + 1, sum + ((at(u, v) >> shift) land 255u))
    end else
        sum

fn mean_at(at: PixelAt, x: PxNat, y: PxNat, radius: natLte(16), w: PxPos, h: PxPos): Pixel = let
    fn mean(
        at: PixelAt,
        x: PxNat,
        y: PxNat,
        radius: natLte(16),
        w: PxPos,
        h: PxPos,
        shift: natLt(32)
    ): uint = (taps_sum(at, x, y, radius, w, h, shift, 0, 0u) + 40u) / 81u
in
    0xFF000000u lor (mean(at, x, y, radius, w, h, 16) << 16) lor (mean(
        at,
        x,
        y,
        radius,
        w,
        h,
        8
    ) << 8) lor mean(at, x, y, radius, w, h, 0)
end

(* What the blurred scene shows before the capture. *)
fn blurred_scene(x: PxNat, y: PxNat): Pixel =
    if x >= 20 andalso x < 50 andalso y >= 10 andalso y < 40 then
        RED_PIXEL
    else if x >= 45 andalso y >= 50 then
        GREEN_PIXEL
    else
        GROUND

fn case_blur(r: !Rend): Missed = let
    val () = rend_begin(r, 80, 70)
    val () = rend_rect(r, 20, 10, 30, 30, RED)
    val () = rend_rect(r, 45, 50, 35, 20, GREEN)
    val () = rend_capture(r)
    (* drawn after the capture: no blur reads it *)
    val () = rend_rect(r, 0, 0, 80, 35, WHITE)
    val () = rend_blur_rect(r, 0, 0, 80, 30, 3)
    val () = rend_blur_rect(r, 10, 40, 60, 30, 6)
    val () = rend_blur_rect(r, 75, 35, 30, 4, 1)
    val () = rend_blur_rect(r, 0, 35, 0, 4, 1)
    val wrong =
        box_against(
            "blur_upper",
            r,
            0,
            0,
            80,
            30,
            1u,
            lam (x, y) => mean_at(lam (u, v) => blurred_scene(u, v), x, y, 3, 80, 70)
        )
            + box_against(
                "blur_lower",
                r,
                10,
                40,
                70,
                70,
                1u,
                lam (x, y) => mean_at(lam (u, v) => blurred_scene(u, v), x, y, 6, 80, 70)
            )
            + box_against("blur_none", r, 0, 30, 80, 35, 0u, lam (_, _) => 0xFFFFFFFFu)
            + box_against("blur_beside", r, 0, 40, 10, 70, 0u, lam (x, y) => blurred_scene(x, y))
    (* nothing is captured: nothing is blurred *)
    val () = rend_begin(r, 80, 70)
    val () = rend_rect(r, 20, 10, 30, 30, RED)
    val () = rend_blur_rect(r, 0, 0, 80, 70, 3)
in
    wrong + check_pixel("blur_without_capture", r, 19, 10, GROUND)
end

(* The alpha of the graphics card's buffer decides how much of a blur shows: half of white leaves
   (128 * 128 + 255 * 127) / 255 = 191 of 255 there, so a quarter of what is below stays. *)
fn case_blur_alpha(r: !Rend): Missed = let
    val () = rend_begin(r, 80, 70)
    val () = rend_rect(r, 0, 0, 80, 70, 0xFFFFFF80u)
    val () = rend_capture(r)
    val () = rend_rect(r, 0, 0, 80, 70, 0x000000FFu)
    val () = rend_blur_rect(r, 0, 0, 80, 35, 2)
    (* 138 * 191 / 255 = 103.4 *)
    val half =
        check_pixel("blur_alpha", r, 40, 20, 0xFF676767u)
            + check_pixel("blur_alpha_edge", r, 0, 0, 0xFF676767u)
            + check_pixel("blur_alpha_below", r, 40, 35, 0xFF000000u)
    (* a share of 1 / 255 of white leaves 22 and an alpha of 254: the white below shows by one level *)
    val () = rend_begin(r, 80, 70)
    val () = rend_rect(r, 0, 0, 80, 70, 0xFFFFFF01u)
    val () = rend_capture(r)
    val () = rend_rect(r, 0, 0, 80, 70, WHITE)
    val () = rend_blur_rect(r, 0, 0, 80, 35, 2)
in
    half + check_pixel("blur_nearly_opaque", r, 40, 20, 0xFF171717u)
end

(* A frame wider than the blur's stride and higher than several strips: see-through boxes on its left,
   opaque ones all over. *)
#define PARTS_W 620
#define PARTS_H 100

fun parts_boxes{i:nat | i <= 60} .<60-i>. (r: !Rend, i: int(i)): void =
    if i < 60 then let
        val x = i * 37 % 610
        val y = i * 23 % 95
        val shade = 0x2050A000u * g0int2uint_int_uint(i * 5 + 1)
        val alpha = (
            if x < 300 then
                g0int2uint_int_uint(i * 4 + 9)
            else
                0xFFu
        ): uint
        val () = rend_rect(r, x, y, 12 + i % 40, 5 + i % 17, (shade land 0xFFFFFF00u) lor alpha)
    in
        parts_boxes(r, i + 1)
    end else
        ()

fn parts_scene(r: !Rend): void = let
    val () = rend_begin(r, PARTS_W, PARTS_H)
    val () = parts_boxes(r, 0)
in
    rend_capture(r)
end

(* The whole frame blurred box by box: no box has rows enough to take sums from a row above. *)
#define PART_W 31
#define PART_H 5

fun blur_parts{i:nat | i <= 400} .<400-i>. (r: !Rend, i: int(i), radius: PxPos): void =
    if i < 400 then let
        val () = rend_blur_rect(r, i % 20 * PART_W, i / 20 * PART_H, PART_W, PART_H, radius)
    in
        blur_parts(r, i + 1, radius)
    end else
        ()

(* A blur does not depend on how much of it is painted at once. *)
fn blur_in_parts(r: !Rend, name: string, radius: PxPos): natLte(1) = let
    val s = render_over()
    val () = parts_scene(r)
    val () = rend_blur_rect(r, 0, 0, PARTS_W, PARTS_H, radius)
    val () = parts_scene(s)
    val () = blur_parts(s, 0, radius)
    val same = check(name, frames_apart(r, s) = 0u)
    val () = rend_close(s)
in
    same
end

fn case_blur_parts(r: !Rend): Missed =
    blur_in_parts(r, "blur_parts_1", 1)
        + blur_in_parts(r, "blur_parts_6", 6)
        + blur_in_parts(r, "blur_parts_8", 8)
        + blur_in_parts(r, "blur_parts_9", 9)
        + blur_in_parts(r, "blur_parts_10", 10)
        + blur_in_parts(r, "blur_parts_24", 24)
        + blur_in_parts(r, "blur_parts_200", 200)
        + blur_in_parts(r, "blur_parts_2000", 2000)

(* A blur, and another one where it ends, painted in either order: the lower one takes sums of the upper
   one's rows only when it is the same blur going on. *)
fn blur_below(r: !Rend, name: string, x: DrawPlace, w: WindowY, radius: PxPos): natLte(1) = let
    val s = render_over()
    val () = parts_scene(r)
    val () = rend_blur_rect(r, 10, 0, 280, 50, 8)
    val () = rend_blur_rect(r, x, 50, w, 50, radius)
    val () = parts_scene(s)
    val () = rend_blur_rect(s, x, 50, w, 50, radius)
    val () = rend_blur_rect(s, 10, 0, 280, 50, 8)
    val same = check(name, frames_apart(r, s) = 0u)
    val () = rend_close(s)
in
    same
end

(* Two blurs of one capture whose rows alternate from strip to strip. *)
fn blur_beside(r: !Rend): natLte(1) = let
    val s = render_over()
    val () = parts_scene(r)
    val () = rend_blur_rect(r, 0, 0, 300, PARTS_H, 8)
    val () = rend_blur_rect(r, 310, 0, 300, PARTS_H, 6)
    val () = parts_scene(s)
    val () = rend_blur_rect(s, 310, 0, 300, PARTS_H, 6)
    val () = rend_blur_rect(s, 0, 0, 300, PARTS_H, 8)
    val same = check("blur_beside_another", frames_apart(r, s) = 0u)
    val () = rend_close(s)
in
    same
end

fn case_blur_beside(r: !Rend): Missed =
    blur_beside(r)
        + blur_below(r, "blur_goes_on", 10, 280, 8)
        + blur_below(r, "blur_below_of_another_radius", 10, 280, 6)
        + blur_below(r, "blur_below_wider", 10, 340, 8)
        + blur_below(r, "blur_below_elsewhere", 40, 280, 8)

(* A frame high enough that the rows kept for its blurs are used over and over. *)
#define TALL_W 90
#define TALL_H 700

fun tall_boxes{i:nat | i <= 150} .<150-i>. (r: !Rend, i: int(i)): void =
    if i < 150 then let
        val shade = 0x2050A000u * g0int2uint_int_uint(i * 5 + 1)
        val alpha = g0int2uint_int_uint(if i % 2 = 0 then 255 else i + 9)
        val color = (shade land 0xFFFFFF00u) lor alpha
        val () = rend_rect(r, i * 37 % 80, i * 53 % 690, 12 + i % 40, 5 + i % 17, color)
    in
        tall_boxes(r, i + 1)
    end else
        ()

fn tall_scene(r: !Rend): void = let
    val () = rend_begin(r, TALL_W, TALL_H)
in
    tall_boxes(r, 0)
end

(* The blurs of a menu over the whole frame, and more over them. *)
fn tall_blurs(r: !Rend, y: DrawPlace, h: WindowY, one: PxPos, two: PxPos): void = let
    val () = rend_blur_rect(r, 0, y, TALL_W, h, one)
    val () = rend_rect(r, 0, 0, TALL_W, TALL_H, 0x00000050u)
    val () = rend_blur_rect(r, 20, 300, 50, 200, two)
in
    rend_rrect(r, 25, 310, 30, 150, 6, 0xFFFFFF60u)
end

(* A frame with one capture is painted from the top down, one with several as a whole: a capture that
   nothing reads sends the same picture the other way. *)
fn painted_both_ways(
    r: !Rend,
    name: string,
    y: DrawPlace,
    h: WindowY,
    one: PxPos,
    two: PxPos
): natLte(1) = let
    val s = render_over()
    val () = tall_scene(r)
    val () = rend_capture(r)
    val () = tall_blurs(r, y, h, one, two)
    val () = tall_scene(s)
    val () = rend_capture(s)
    val () = rend_capture(s)
    val () = tall_blurs(s, y, h, one, two)
    val same = check(name, frames_apart(r, s) = 0u)
    val () = rend_close(s)
in
    same
end

fn case_downwards(r: !Rend): Missed =
    painted_both_ways(r, "downwards", 0, TALL_H, 8, 6)
        + painted_both_ways(r, "downwards_near", 0, TALL_H, 1, 1)
        + painted_both_ways(r, "downwards_far", 0, TALL_H, 6, 40)
        + painted_both_ways(r, "downwards_no_rows_kept", 0, TALL_H, 10, 9)
        + painted_both_ways(r, "downwards_box", 77, 301, 9, 3)
        + painted_both_ways(r, "downwards_last_rows", 690, 10, 2, 700)
        + painted_both_ways(r, "downwards_no_upper_blur", 0, 0, 8, 6)

(* What an opaque fill of the whole frame hides is not painted; one that leaves a column, a row or a
   share of it is not such a fill. *)
fn case_hidden(r: !Rend): Missed = let
    fn under(r: !Rend, x: DrawPlace, y: DrawPlace, w: WindowY, h: WindowY, c: uint): void = let
        val () = rend_begin(r, 80, 70)
        val () = rend_rect(r, 0, 0, 80, 70, WHITE)
    in
        rend_rect(r, x, y, w, h, c)
    end

    val () = under(r, 0, 0, 80, 70, RED)
    val all = check_pixel("hidden_all", r, 0, 0, RED_PIXEL)
    val () = under(r, 1, 0, 79, 70, RED)
    val left = check_pixel("hidden_but_left", r, 0, 69, 0xFFFFFFFFu)
    val () = under(r, 0, 0, 79, 70, RED)
    val right = check_pixel("hidden_but_right", r, 79, 0, 0xFFFFFFFFu)
    val () = under(r, 0, 1, 80, 69, RED)
    val upper = check_pixel("hidden_but_upper", r, 40, 0, 0xFFFFFFFFu)
    val () = under(r, 0, 0, 80, 69, RED)
    val lower = check_pixel("hidden_but_lower", r, 40, 69, 0xFFFFFFFFu)
    val () = under(r, 0, 0, 80, 70, 0x000000FEu)
in
    all + left + right + upper + lower + check_pixel("hidden_but_a_share", r, 40, 40, 0xFF010101u)
end

implement main0() = let
    val before = mem_live()
    val r = render_over()
    val errors =
        case_ground(r)
            + case_rect(r)
            + case_far(r)
            + case_shared_edge(r)
            + case_no_number(r)
            + case_clip(r)
            + case_alpha(r)
            + case_gradient(r)
            + case_glyph(r)
            + case_glyph_scaled(r)
            + case_picture(r)
            + case_atlas(r)
            + case_round(r)
            + case_blur(r)
            + case_blur_alpha(r)
            + case_blur_parts(r)
            + case_blur_beside(r)
            + case_downwards(r)
            + case_hidden(r)
    val () = rend_close(r)
    val balanced = mem_live() = before
    val () = println!("event=cpu_pixels_contracts errors=", errors, " balanced=", balanced)
in
    if errors > 0 orelse ~balanced then
        exit(1)
    else
        ()
end
