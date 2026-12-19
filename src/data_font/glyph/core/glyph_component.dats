#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"

fn has(flags: int, mask: int):<1> bool = anth_bit(flags, mask) = 1

fn number(v: int):<> double = g0int2float_int_double(v)

fn f214{c,at:nat | at + 2 <= c}(b: !BufN(c), at: int(at)):<> double =
    number(sfnt_s16(b, at)) / 16384.0

(* The bytes after the glyph index and the flags: two arguments (words or bytes) and the
   optional scale words. *)
fn arg_bytes(flags: int):<1> [a:int | 2 <= a; a <= 4] int(a) = if has(flags, 1) then 4 else 2

fn matrix_size(flags: int):<1> [m:int | 0 <= m; m <= 8] int(m) =
    if has(flags, 8) then
        2
    else if has(flags, 64) then
        4
    else if has(flags, 128) then
        8
    else
        0

(* At most one of the three scale flags (one scale, x and y scales, the 2x2 matrix) may be set. *)
fn matrix_flags_valid(flags: int):<1> bool = let
    val uniform = has(flags, 8)
    and xy = has(flags, 64)
    and full = has(flags, 128)
in
    not((uniform andalso xy) orelse (uniform andalso full) orelse (xy andalso full))
end

fn matrix_read{c,q,m:nat | q + m <= c; q + m <= SZ_MAX; m <= 8}(
    b: !BufN(c),
    q: int(q),
    m: int(m)
):<> GlyphMatrix =
    if m = 2 then let
        val s = f214(b, q)
    in
        @{xx = s, xy = 0.0, yx = 0.0, yy = s}
    end else if m = 4 then
        @{xx = f214(b, q), xy = 0.0, yx = 0.0, yy = f214(b, q + 2)}
    else if m = 8 then
        @{xx = f214(b, q), xy = f214(b, q + 4), yx = f214(b, q + 2), yy = f214(b, q + 6)}
    else
        @{xx = 1.0, xy = 0.0, yx = 0.0, yy = 1.0}

(* A word or byte argument is signed when the xy-values flag asks for it. *)
datatype ArgumentSign =
      SignedArgument
    | UnsignedArgument

fun argument_sign_of(flags: int):<1> ArgumentSign =
    if has(flags, 2) then
        SignedArgument()
    else
        UnsignedArgument()

fn signed_word(
    sign: ArgumentSign,
    v: [v:nat | v <= 65535] int(v)
):<> [r:int | ~32768 <= r; r <= 65535] int(r) =
    case+ sign of
    | SignedArgument() => if v >= 32768 then v - 65536 else v
    | UnsignedArgument() => v

fn signed_byte(
    sign: ArgumentSign,
    v: [v:nat | v <= 255] int(v)
):<> [r:int | ~32768 <= r; r <= 65535] int(r) =
    case+ sign of
    | SignedArgument() => if v >= 128 then v - 256 else v
    | UnsignedArgument() => v

fn offset_mode_of(flags: int):<1> ComponentOffset =
    if has(flags, 2048) andalso not(has(flags, 4096)) then
        ScaledOffset()
    else
        UnscaledOffset()

fn placement_of{a,c:int | ~32768 <= a; a <= 65535; ~32768 <= c; c <= 65535}(
    flags: int,
    arg1: int(a),
    arg2: int(c)
):<1> ComponentPlacement =
    @{points = not(has(flags, 2)), first = arg1, second = arg2, mode = offset_mode_of(flags)}

(* Both arguments lie in the 2 or 4 bytes after the glyph index and the flags. *)
fn component_placement{c,at,a:nat | at + 4 + a <= c; at + 4 + a <= SZ_MAX; 2 <= a; a <= 4}(
    b: !BufN(c),
    at: int(at),
    a: int(a),
    flags: int
):<1> ComponentPlacement =
    if a = 4 then let
        val sign = argument_sign_of(flags)
    in
        placement_of(
            flags,
            signed_word(sign, sfnt_u16(b, at + 4)),
            signed_word(sign, sfnt_u16(b, at + 6))
        )
    end else let
        val sign = argument_sign_of(flags)
        val pair = sfnt_u16(b, at + 4)
        val first = pair / 256
    in
        placement_of(flags, signed_byte(sign, first), signed_byte(sign, pair - 256 * first))
    end

fn component_record
    {c,at,a,m,p,l,g:nat |
        at + 4 + a + m <= c;
        at + 4 + a + m <= SZ_MAX;
        2 <= a;
        a <= 4;
        m <= 8;
        g <= 65535;
        p + 4 + a + m <= l;
        p + 4 + a + m <= SZ_MAX
    }
(
    b: !BufN(c),
    at: int(at),
    p: int(p),
    l: int(l),
    flags: int,
    gi: int(g),
    a: int(a),
    m: int(m)
):<1> GlyphComponentOf(p, l) =
    @{
        glyph = gi,
        placement = component_placement(b, at, a, flags),
        matrix = matrix_read(b, at + 4 + a, m),
        next = p + 4 + a + m,
        more = has(flags, 32),
        use_metrics = has(flags, 512),
        round_grid = has(flags, 4),
        instructions = has(flags, 256)
    }

implement glyph_component_read(b, o, l, p, glyphs) =
    if l - p < 4 then
        InvalidComponent()
    else let
        val at = o + p
        val flags = sfnt_u16(b, at)
        val gi = sfnt_u16(b, at + 2)
        val a = arg_bytes(flags)
        val m = matrix_size(flags)
    in
        if not(matrix_flags_valid(flags)) then
            InvalidComponent()
        else if 4 + a + m > l - p then
            InvalidComponent()
        else if gi >= glyphs then
            InvalidComponent()
        else
            ParsedComponent(component_record(b, at, p, l, flags, gi, a, m))
    end

implement glyph_identity() =
    @{matrix = @{xx = 1.0, xy = 0.0, yx = 0.0, yy = 1.0}, dx = 0.0, dy = 0.0}

implement glyph_matrix_point(m, x, y) = @(m.xx * x + m.xy * y, m.yx * x + m.yy * y)

fn matrix_product(a: GlyphMatrix, b: GlyphMatrix):<> GlyphMatrix =
    @{
        xx = a.xx * b.xx + a.xy * b.yx,
        xy = a.xx * b.xy + a.xy * b.yy,
        yx = a.yx * b.xx + a.yy * b.yx,
        yy = a.yx * b.xy + a.yy * b.yy
    }

fn component_offset(child: GlyphComponent):<> @(double, double) = let
    val p = child.placement
in
    if p.points then
        @(0.0, 0.0)
    else
        case+ p.mode of
        | UnscaledOffset() => @(number(p.first), number(p.second))
        | ScaledOffset() => glyph_matrix_point(child.matrix, number(p.first), number(p.second))
end

implement glyph_component_transform(parent, child) = let
    val @(x, y) = component_offset(child)
    val @(dx, dy) = glyph_matrix_point(parent.matrix, x, y)
in
    @{
        matrix = matrix_product(parent.matrix, child.matrix),
        dx = parent.dx + dx,
        dy = parent.dy + dy
    }
end
