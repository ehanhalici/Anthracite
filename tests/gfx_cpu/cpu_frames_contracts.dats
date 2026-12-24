(* Which bands of rows the processor paints again (src/gfx_cpu), what it tells the surface of them, and
   that a frame painted band by band is the frame painted from the ground. No window. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"
staload "mem.sats"
staload "airlock.sats"
#include "mem_array.hats"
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
macdef GREEN = 0x00FF00FFu
macdef WHITE = 0xFFFFFFFFu

(* Four bands of 16 rows, 200 pixels each; the last one is 4 rows high. *)
#define WIDE 200
#define HIGH 52

(* ---- Textures of 32 x 32 texels whose content follows from a number ---- *)

#define SIDE 32

fn stir(v: uint): uint = let
    val v = (v lxor (v >> 15)) * 0x2C1B3C6Du
    val v = (v lxor (v >> 12)) * 0x297A2D39u
in
    v lxor (v >> 15)
end

fn below{n:pos}(v: uint, n: int(n)): natLt(n) = let
    val v = int_word(g0uint2int_uint_int((v >> 1) land 0x3FFFFFFFu))
in
    max(0, v) % n
end

fun noise{n:nat | n <= 4096}{i:nat | i <= n} .<n-i>. (
    b: !BufN(n),
    n: int(n),
    i: int(i),
    content: uint
): void =
    if i < n then let
        val v = stir(content * 65537u + g0int2uint_int_uint(i))
        (* a third of the texels is empty, a third full, as in a glyph *)
        val level = (
            case+ below(v, 3) of
            | 0 => 0
            | 1 => 255
            | _ => below(v >> 8, 256)
        ): natLt(256)
        val () = bufn_set(b, i, level)
    in
        noise(b, n, i + 1, content)
    end else
        ()

fn cover_write(r: !Rend, tex: Tex, content: uint): void = let
    val b = bufn_make(1024)
    val () = noise(b, 1024, 0, content)
    prval pf = mul_make{31,32}()
    val () = rend_tex_sub_r8(pf | r, tex, 0, 0, SIDE, SIDE, b, SIDE, 0)
in
    bufn_free(b)
end

fn cover_make(r: !Rend, content: uint): Tex = let
    val tex = rend_tex_r8(r, SIDE, SIDE)
    val () = cover_write(r, tex, content)
in
    tex
end

fn picture_make(r: !Rend, content: uint): Tex = let
    val b = bufn_make(4096)
    val () = noise(b, 4096, 0, content)
    prval pf = mul_make{32,32}()
    val tex = rend_tex_rgba(pf | r, SIDE, SIDE, b)
    val () = bufn_free(b)
in
    tex
end

fn letter(r: !Rend, tex: Tex, x: natLte(1000), y: natLte(1000), n: natLt(16)): void = let
    val u = n_i2d(n % 4) * 0.25
    val v = n_i2d(n / 4) * 0.25
in
    rend_quad(r, tex, ShadeAlpha(), x, y, 8, 8, u, v, u + 0.25, v + 0.25, WHITE)
end

(* ---- Which bands ---- *)

fn frame_with(r: !Rend, tex: Tex, y: natLte(1000), n: natLt(16)): void = let
    val () = rend_begin(r, WIDE, HIGH)
    val () = rend_rect(r, 0, 0, 60, HIGH, 0x202020FFu)
    val () = letter(r, tex, 10, 4, 1)
    val () = letter(r, tex, 30, y, n)
    val () = rend_flush(r)
in
end

fn case_bands(r: !Rend): Missed = let
    val tex = cover_make(r, 1u)
    val other = cover_make(r, 2u)
    val () = frame_with(r, tex, 35, 2)
    val first = check("first_all", changed_bands(r) = 15u)
    val () = frame_with(r, tex, 35, 2)
    val same = check("same_none", changed_bands(r) = 0u)
    val () = frame_with(r, tex, 35, 3)
    val one = check("letter_one_band", changed_bands(r) = 4u)
    val () = frame_with(r, tex, 28, 3)
    val moved = check("letter_between_bands", changed_bands(r) = 6u)
    val () = frame_with(r, tex, 48, 3)
    val last = check("letter_last_band", changed_bands(r) = 14u)
    val () = frame_with(r, tex, 500, 3)
    val gone = check("letter_gone", changed_bands(r) = 8u)
    val () = cover_write(r, other, 3u)
    val () = frame_with(r, tex, 500, 3)
    val apart = check("other_texture_none", changed_bands(r) = 0u)
    val () = cover_write(r, tex, 3u)
    val () = frame_with(r, tex, 500, 3)
    val content = check("texture_its_bands", changed_bands(r) = 1u)
    val () = rend_tex_free(r, tex)
    val () = rend_tex_free(r, other)
in
    first + same + one + moved + last + gone + apart + content
end

(* Two rectangles that overlap in band 1, drawn in one order or the other. *)
fn two_rects(r: !Rend, first: uint, second: uint, clip_w: natLte(200)): void = let
    val () = rend_begin(r, WIDE, HIGH)
    val (open_pf | whole) = rend_clip_push(r, 0, 0, clip_w, HIGH)
    val () = rend_rect(r, 10, 20, 10, 10, first)
    val () = rend_rect(r, 10, 20, 10, 10, second)
    val () = rend_clip_pop(open_pf | r, whole)
in
end

fn case_order(r: !Rend): Missed = let
    val () = two_rects(r, RED, GREEN, 200)
    val () = frame_show(r)
    val () = two_rects(r, GREEN, RED, 200)
    val order = check("order_changes", changed_bands(r) = 2u)
    val red = check_pixel("order_last_wins", r, 12, 22, 0xFFFF0000u)
    val () = two_rects(r, GREEN, RED, 15)
    val clip = check("clip_changes", changed_bands(r) = 2u)
    val () = two_rects(r, GREEN, RED, 5)
    val none = check("clip_empties", changed_bands(r) = 2u)
    val () = two_rects(r, RED, GREEN, 5)
    val out = check("clipped_out_is_nothing", changed_bands(r) = 0u)
    val () = rend_begin(r, WIDE, HIGH)
    val () = rend_rect(r, 10, 20, 10, 10, 0xFF000000u)
    val () = rend_quad(r, tex_none(), ShadeAlpha(), 0, 0, WIDE, HIGH, 0.0, 0.0, 1.0, 1.0, WHITE)
    val clear = check("clear_is_nothing", changed_bands(r) = 0u)
in
    order + red + clip + none + out + clear
end

fn case_size(r: !Rend): Missed = let
    val () = rend_begin(r, WIDE, HIGH)
    val () = frame_show(r)
    val () = rend_begin(r, WIDE + 1, HIGH)
    val wider = check("wider_all", changed_bands(r) = 15u)
    val () = rend_begin(r, WIDE + 1, 17)
    val lower = check("lower_all", changed_bands(r) = 3u)
    val () = rend_begin(r, WIDE, HIGH)
    (* a size asked for and left again before anything was painted *)
    val () = rend_begin(r, WIDE + 1, 17)
    val back = check("back_all", changed_bands(r) = 3u)
    val () = rend_begin(r, WIDE + 1, 17)
    val same = check("size_kept_none", changed_bands(r) = 0u)
    val () = frame_lost(r)
    val lost = check("lost_all", changed_bands(r) = 3u)
in
    wider + lower + back + same + lost
end

(* A window no memory holds the pixels of: as many rows as fit are drawn, and it is told in the log.
   One row of the widest window is 2^24 pixels, and 2^28 - 1 fit. *)
fn case_too_large(r: !Rend): Missed = let
    val () = rend_begin(r, 16777216, 16777216)
    val () = rend_rect(r, 16777215, 14, 1, 1, RED)
    val () = rend_rect(r, 0, 15, 5, 5, RED)
    val wrong =
        check("too_large_rows", frame_rows(r) = 15)
            + check_pixel("too_large_last", r, 16777215, 14, 0xFFFF0000u)
            + check_pixel("too_large_below", r, 0, 15, 0u)
            + check_pixel("too_large_ground", r, 0, 14, GROUND)
    val () = rend_begin(r, 1, 1)
in
    wrong + check_pixel("small_again", r, 0, 0, GROUND)
end

(* ---- Scenes by chance ---- *)

(* What the textures of a scene hold before its first piece and after it changed on the way: the
   contents by their numbers. *)
typedef SceneTextures = @{
    cover = Tex,
    picture = Tex
}

fn textures_free(r: !Rend, t: SceneTextures): void = let
    val () = rend_tex_free(r, t.cover)
in
    rend_tex_free(r, t.picture)
end

(* Colours: opaque ones, thin ones and clear ones. *)
fn color_by(v: uint): uint =
    case+ below(v >> 24, 4) of
    | 0 => v land 0xFFFFFF00u
    | 1 => v
    | _ => v lor 255u

fn spot(v: uint): intBtw(~40, 260) = below(v, 300) - 40

(* One piece: what it is follows from its number alone. *)
fn piece_by(r: !Rend, t: SceneTextures, v: uint): void = let
    val a = stir(v)
    val b = stir(a)
    val c = stir(b)
    val d = stir(c)
    val x = spot(a)
    val y = spot(a >> 10)
    val w = below(b, 120) - 10
    val h = below(b >> 10, 60) - 5
    val color = color_by(c)
    val e = stir(d)
in
    case+ below(d, 9) of
    | 0 => rend_rect(r, x, y, w, h, color)
    | 1 => rend_rect_grad(r, x, y, w, h, color, color_by(e))
    | 2 => rend_rrect(r, x, y, w, h, below(e, 30), color)
    | 3 => rend_rrect_ex(
            r,
            x,
            y,
            w,
            h,
            below(e, 20),
            below(e >> 5, 20),
            below(e >> 10, 40),
            below(e >> 15, 10),
            color,
            color_by(e),
            below(e >> 20, 5),
            stir(e),
            below(e >> 24, 12)
        )
    | 4 => rend_quad_pixels(
            r,
            t.cover,
            ShadeAlpha(),
            n_i2d(x) + 0.37,
            n_i2d(y) + 0.61,
            n_i2d(w),
            n_i2d(h),
            0.1,
            0.0,
            0.9,
            1.0,
            color
        )
    | 5 =>
        rend_quad(r, t.picture, ShadeRgba(), x, y, w, h, 0.0, 0.0, 1.0, 1.0, color lor 0xFFFFFF00u)
    | 6 => rend_quad(r, t.picture, ShadeRgba(), x, y, 32, 32, 0.0, 0.0, 1.0, 1.0, WHITE)
    | _ => rend_quad(r, t.cover, ShadeAlpha(), x, y, 16, 24, 0.25, 0.25, 0.75, 1.0, color)
end

(* Frame f of the scenes: piece e is another one every e + 3 frames, so most pieces stay from one frame
   to the next. *)
#define FRAMES 240

typedef FrameNumber = natLt(FRAMES)

fn piece_number(e: natLt(100), f: FrameNumber): uint = let
    val e = g0int2uint_int_uint(e)
in
    stir(e * 1000u + g0int2uint_int_uint(f) / (e + 3u) + 7u)
end

(* The pieces i .. n; every third one inside a clip of its own. *)
fun pieces_from{n:nat | n < 100}{i:nat | i <= n} .<n-i>. (
    r: !Rend,
    t: SceneTextures,
    f: FrameNumber,
    n: int(n),
    i: int(i)
): void =
    if i < n then let
        val v = piece_number(i, f)
        val () =
            if i % 3 = 0 then let
                val c = stir(v + 1u)
                val (open_pf | whole) = rend_clip_push(
                    r,
                    spot(c),
                    below(c >> 9, 80),
                    below(c >> 16, 200),
                    below(c >> 20, 90)
                )
                val () = piece_by(r, t, v)
            in
                rend_clip_pop(open_pf | r, whole)
            end else
                piece_by(r, t, v)
    in
        pieces_from(r, t, f, n, i + 1)
    end else
        ()

(* Now and then the window has another size, the atlas starts over in the middle of a frame, and what
   lies behind the last pieces is blurred. *)
fn scene_w(f: FrameNumber): intBtwe(200, 216) = 200 + 8 * ((f / 40) % 3)

fn scene_h(f: FrameNumber): intBtwe(100, 130) = 100 + 30 * ((f / 40) % 2)

fn scene_starts_over(f: FrameNumber): bool = f % 23 = 5

fn scene_blurs(f: FrameNumber): bool = (f / 8) % 4 = 2

fn scene_content(f: FrameNumber): uint = g0int2uint_int_uint(1 + f / 31)

fn scene_draw(r: !Rend, t: SceneTextures, f: FrameNumber): void = let
    val () = rend_begin(r, scene_w(f), scene_h(f))
    val () = pieces_from(r, t, f, 25, 0)
    val () =
        if scene_starts_over(f) then let
            val () = rend_flush(r)
        in
            cover_write(r, t.cover, scene_content(f) + 500u)
        end else
            ()
    val () = pieces_from(r, t, f, 40, 25)
    val () =
        if scene_blurs(f) then let
            val () = rend_capture(r)
            val () = rend_blur_rect(r, 20, 10, 100, 60, 3)
            val () = rend_blur_rect(r, 100, 50, 300, 300, 5)
        in
            pieces_from(r, t, f, 45, 40)
        end else
            ()
in
    rend_flush(r)
end

(* The atlas holds what frame f begins with; it is written only when that is something else than what
   the frame before left. *)
fn scene_prepare(r: !Rend, t: SceneTextures, f: FrameNumber): void =
    if f > 0 then
        if scene_starts_over(f - 1) orelse scene_content(f) <> scene_content(f - 1) then
            cover_write(r, t.cover, scene_content(f))
        else
            ()
    else
        ()

(* The same frame painted by a renderer that never painted another. *)
fn scene_from_ground(r: !Rend, f: FrameNumber): uint = let
    val s = render_over()
    val t = @{cover = cover_make(s, scene_content(f)), picture = picture_make(s, 9u)}: SceneTextures
    val () = scene_draw(s, t, f)
    val most = frames_apart(r, s)
    val () = textures_free(s, t)
    val () = rend_close(s)
in
    most
end

(* ---- Three buffers in turn, as a Wayland window has them ---- *)

#define BUFFERS 3
#define BUFFER_PIXELS 28080

typedef BufferKept = @{
    age = FrameAge,
    w = PxNat,
    h = PxNat
}

fun rows_copied
    {l:addr}
    {c,n:nat | n <= c; c <= PIXELS_MAX}
    {w,h:nat | w <= PX_MAX; h <= PX_MAX}
    {m,o:nat | o + n <= m; m <= PIXELS_MAX}
    {b:nat | b <= h}
    {a:nat | a <= b}
    .<b-a>.
(
    pf: MUL(h, w, n) | pixels: &(@[Pixel][c]),
    w: int(w),
    kept: !arrayptr(Pixel, l, m),
    from: int(o),
    a: int(a),
    b: int(b)
): void =
    if a < b then let
        val row = row_start(pf | a, w)
        val () = run_copy(pixels, row, kept, from + row, w)
    in
        rows_copied(pf | pixels, w, kept, from, a + 1, b)
    end else
        ()

fun runs_copied
    {l,l2:addr}
    {c,n,k:nat | n <= c; c <= PIXELS_MAX}
    {w,h:nat | w <= PX_MAX; h <= PX_MAX}
    {m,o:nat | o + n <= m; m <= PIXELS_MAX}
    {y:nat | y <= h}
    .<h-y>.
(
    pf: MUL(h, w, n) | r: !RendLent(l, k, h),
    pixels: &(@[Pixel][c]),
    w: int(w),
    h: int(h),
    kept: !arrayptr(Pixel, l2, m),
    from: int(o),
    y: int(y),
    after: FrameAge,
    rows: natLte(y)
): natLte(h) = let
    val run = frame_changed(r, y, after)
    val a = run.first
    val b = run.last
in
    if a < b then let
        val () = rows_copied(pf | pixels, w, kept, from, a, b)
    in
        runs_copied(pf | r, pixels, w, h, kept, from, b, after, rows + (b - a))
    end else
        rows
end

fun kept_apart
    {l:addr}
    {c,n:nat | n <= c; c <= PIXELS_MAX}
    {m,o:nat | o + n <= m; m <= PIXELS_MAX}
    {i:nat | i <= n}
    .<n-i>.
(
    pixels: &(@[Pixel][c]),
    kept: !arrayptr(Pixel, l, m),
    from: int(o),
    n: int(n),
    i: int(i),
    apart: natLte(i)
): natLte(n) =
    if i < n then let
        val one = array_get_at_gint<Pixel>(pixels, i)
        val two = arrayptr_get_at(kept, from + i)
    in
        kept_apart(pixels, kept, from, n, i + 1, if one = two then apart else apart + 1)
    end else
        apart

typedef BufferFilled = @{
    rows = PxNat,
    apart = natLte(PIXELS_MAX)
}

(* The buffer of the tests at from takes the rows of the lent frame it lacks. *)
fn frame_taken
    {l,l2:addr}
    {c,n,k:nat | n <= c; c <= PIXELS_MAX}
    {w,h:nat | w <= PX_MAX; h <= PX_MAX}
    {m,o:nat | o + BUFFER_PIXELS <= m; m <= PIXELS_MAX}
(
    pf: MUL(h, w, n) | r: !RendLent(l, k, h),
    pixels: &(@[Pixel][c]),
    w: int(w),
    h: int(h),
    n: int(n),
    kept: !arrayptr(Pixel, l2, m),
    from: int(o),
    after: FrameAge
): BufferFilled =
    if n <= BUFFER_PIXELS then let
        val rows = runs_copied(pf | r, pixels, w, h, kept, from, 0, after, 0)
    in
        @{rows = rows, apart = kept_apart(pixels, kept, from, n, 0, 0)}
    end else
        @{rows = 0, apart = n}

(* Buffer k takes the rows it lacks; then it holds the frame. *)
fn buffer_fill{l,l2:addr}{k:nat | k < BUFFERS}(
    r: !Rend,
    kept: !arrayptr(Pixel, l, BUFFERS * BUFFER_PIXELS),
    known: !arrayptr(BufferKept, l2, BUFFERS),
    k: int(k)
): BufferFilled = let
    val had = arrayptr_get_at(known, k)
    val (size, pixels | frame) = frame_lend(r)
    val p = frame.pixels
    val (all | n) = frame_row(size | frame.h, frame.w)
    prval () = mul_isfun(all, size)
    val after = (
        if had.w = frame.w andalso had.h = frame.h then
            had.age
        else
            frame_age_none()
    ): FrameAge
    val filled = frame_taken(size | r, !p, frame.w, frame.h, n, kept, k * BUFFER_PIXELS, after)
    val () = arrayptr_set_at(known, k, @{age = frame_age(r), w = frame.w, h = frame.h})
    val () = frame_return(pixels | r)
in
    filled
end

(* ---- All frames ---- *)

typedef Seen = @{
    missed = natLte(1000),
    rows = natLte(1000000),
    of_rows = natLte(1000000)
}

fun frames_from{l,l2:addr}{f:nat | f <= FRAMES} .<FRAMES-f>. (
    r: !Rend,
    t: SceneTextures,
    kept: !arrayptr(Pixel, l, BUFFERS * BUFFER_PIXELS),
    known: !arrayptr(BufferKept, l2, BUFFERS),
    f: int(f),
    seen: Seen
): Seen =
    if f < FRAMES then let
        val () = scene_prepare(r, t, f)
        val () = scene_draw(r, t, f)
        val most = scene_from_ground(r, f)
        val filled = buffer_fill(r, kept, known, below(stir(g0int2uint_int_uint(f)), BUFFERS))
        val wrong = test_miss(most = 0u) + test_miss(filled.apart = 0)
        val () =
            if wrong > 0 then
                println!(
                    "event=scene status=wrong frame=",
                    f,
                    " most=",
                    most,
                    " buffer=",
                    filled.apart
                )
            else
                ()
        val seen = @{
            missed = min(seen.missed + wrong, 1000),
            rows = min(seen.rows + min(filled.rows, 1000), 1000000),
            of_rows = min(seen.of_rows + scene_h(f), 1000000)
        }: Seen
    in
        frames_from(r, t, kept, known, f + 1, seen)
    end else
        seen

fn case_scenes(r: !Rend): Missed = let
    val t = @{cover = cover_make(r, scene_content(0)), picture = picture_make(r, 9u)}: SceneTextures
    val kept = mem_array_make_elt<Pixel>(i2sz(BUFFERS * BUFFER_PIXELS), 0u)
    val known =
        mem_array_make_elt<BufferKept>(i2sz(BUFFERS), @{age = frame_age_none(), w = 0, h = 0})
    val seen = frames_from(r, t, kept, known, 0, @{missed = 0, rows = 0, of_rows = 0})
    val () = mem_array_free<Pixel>(kept, i2sz(BUFFERS * BUFFER_PIXELS))
    val () = mem_array_free<BufferKept>(known, i2sz(BUFFERS))
    val () = textures_free(r, t)
    val () =
        println!("event=scenes frames=", FRAMES, " rows_sent=", seen.rows, " rows=", seen.of_rows)
    (* scenes in which every row changes all the time would show nothing *)
    val spared = check("rows_spared", seen.rows < seen.of_rows)
in
    seen.missed + spared
end

implement main0() = let
    val before = mem_live()
    val r = render_over()
    val errors = case_bands(r) + case_order(r) + case_size(r) + case_too_large(r) + case_scenes(r)
    val () = rend_close(r)
    val balanced = mem_live() = before
    val () = println!("event=cpu_frames_contracts errors=", errors, " balanced=", balanced)
in
    if errors > 0 orelse ~balanced then
        exit(1)
    else
        ()
end
