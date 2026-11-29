(* Contract: degenerate doubles (NaN, Inf, zero scale, huge coordinates) never reach an
   integer pixel coordinate or a quad as non-finite; they take the defined fallback. *)
staload "data_font/private/font_math.sats"
staload "data_font/private/font_run_work.sats"

macdef NUMERIC_LIMIT = 536870911

fun numeric_zero(): double = n_i2d(0)

fun numeric_nan(): double = numeric_zero() / numeric_zero()

fun numeric_inf(): double = n_i2d(1) / numeric_zero()

fun numeric_check(ok: bool): int = if ok then 0 else 1

fun numeric_round_cases(): int =
    numeric_check(ieq(iround(numeric_nan()), 0))
        + numeric_check(ieq(iround(numeric_inf()), NUMERIC_LIMIT))
        + numeric_check(ieq(iround(0.0 - numeric_inf()), 0 - NUMERIC_LIMIT))
        + numeric_check(ieq(iround(1.0e30), NUMERIC_LIMIT))
        + numeric_check(ieq(iround(0.0 - 1.0e30), 0 - NUMERIC_LIMIT))
        + numeric_check(ieq(iround(2.5), 3))
        + numeric_check(ieq(iround(0.0 - 2.5), 0 - 3))
        + numeric_check(ieq(iround(0.4), 0))

fun numeric_finite_cases(): int =
    numeric_check(font_finite(numeric_nan()) = 0.0)
        + numeric_check(font_finite(numeric_inf()) = n_i2d(NUMERIC_LIMIT))
        + numeric_check(font_finite(1.5) = 1.5)
        + numeric_check(font_ratio(5, 0) = 0.0)
        + numeric_check(font_ratio(5, 0 - 3) = 0.0)
        + numeric_check(font_ratio(6, 3) = 2.0)

(* A zero y ppem (degenerate scale) and non-finite origins must give a finite quad. *)
fun numeric_quad_cases(): int = let
    val position: GlyphPosition = @{
        xAdvance = 0,
        yAdvance = 0,
        xOffset = SIGNED_INT_MAX_VALUE,
        yOffset = 0,
        attachment = AttachmentNone(),
        parent = ~1,
        anchorX = 0,
        anchorY = 0
    }
    val g: gmet = @{
        ax = 0,
        bx = SIGNED_INT_MAX_VALUE,
        top = 0,
        bw = 100,
        bh = 10,
        x0 = 0,
        y0 = 0,
        ok = On()
    }
    val scale: GlyphScale = @{units = 0, xPpem = 16, yPpem = 0}
    val q = font_run_quad(@{x = 0, y = 0}, position, scale, g, numeric_nan(), numeric_inf())
    val lim = n_i2d(NUMERIC_LIMIT)
in
    numeric_check(q.x >= 0.0 - lim andalso q.x <= lim)
        + numeric_check(q.y >= 0.0 - lim andalso q.y <= lim)
        + numeric_check(q.w = 0.0)
end

fun numeric_guard_cases(): int = let
    val errors = numeric_round_cases() + numeric_finite_cases() + numeric_quad_cases()
    val () = println!("event=font_numeric_guards errors=", errors)
in
    errors
end
