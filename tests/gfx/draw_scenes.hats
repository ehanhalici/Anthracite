(* The scenes both drawing backends draw, with the same calls and the program's own text engine: the
   runners of OpenGL and of the processor write them to files, that of Direct3D shows them in a window,
   and verify_cpu_drawing.py and verify_dx_drawing.py compare the pixels. The including unit staloads
   mem, arith, pixel, doc_pixel, draw_types, gfx, palette, font and font_text_draw, and includes
   support/test_font_files.hats. *)
#ifndef ANTHRACITE_TEST_DRAW_SCENES_HATS
#define ANTHRACITE_TEST_DRAW_SCENES_HATS

(* What the scenes draw with. *)
vtypedef SceneTools = @{
    font = Font,
    picture = Tex
}

(* ---- A picture of 48 x 32 pixels: colours that run into each other, a hard cross, thin corners ---- *)

#define PICTURE_W 48
#define PICTURE_H 32

fn picture_word{x,y:nat | x < PICTURE_W; y < PICTURE_H}(x: int(x), y: int(y)): uint = let
    val cross = x = 20 orelse y = 11
    val red = g0int2uint_int_uint(if cross then 255 else x * 5)
    val green = g0int2uint_int_uint(if cross then 240 else y * 8)
    val blue = g0int2uint_int_uint(if cross then 10 else 255 - x * 2 - y * 3)
    val alpha = g0int2uint_int_uint(if x + y < 16 then x * 16 + y else 255)
in
    red lor (green << 8) lor (blue << 16) lor (alpha << 24)
end

fun picture_words{i:nat | i <= PICTURE_W * PICTURE_H} .<PICTURE_W*PICTURE_H-i>. (
    b: !BufN(4 * PICTURE_W * PICTURE_H),
    i: int(i)
): void =
    if i < PICTURE_W * PICTURE_H then let
        val word = picture_word(i % PICTURE_W, i / PICTURE_W)
        val () = bufn_set32(b, i, int_word(g0uint2int_uint_int(word)))
    in
        picture_words(b, i + 1)
    end else
        ()

fn picture_open(r: !Rend): Tex = let
    val b = bufn_make(4 * PICTURE_W * PICTURE_H)
    val () = picture_words(b, 0)
    prval pf = mul_make{PICTURE_H,PICTURE_W}()
    val tex = rend_tex_rgba(pf | r, PICTURE_W, PICTURE_H, b)
    val () = bufn_free(b)
in
    tex
end

fn picture(r: !Rend, t: !SceneTools, x: double, y: double, w: double, h: double, c: uint): void =
    rend_quad_pixels(r, t.picture, ShadeRgba(), x, y, w, h, 0.0, 0.0, 1.0, 1.0, c)

(* ---- Text ---- *)

fn say(r: !Rend, t: !SceneTools, x: DrawPlace, y: DrawPlace, text: string, c: uint): void = let
    var b: Buf = buf_make(1)
    val () = buf_push_cstr(b, text)
    val n = buf_len(b)
    val _width: PxNat = font_draw_buf(t.font, r, x, y, b, n, c)
in
    buf_free(b)
end

fn say_scaled{a,d:pos}(
    r: !Rend,
    t: !SceneTools,
    x: DrawPlace,
    y: DrawPlace,
    text: string,
    c: uint,
    more: int(a),
    less: int(d)
): void = let
    var b: Buf = buf_make(1)
    val () = buf_push_cstr(b, text)
    val n = buf_len(b)
    val _width: PxNat = font_draw_scaled_buf(t.font, r, x, y, b, n, c, more, less)
in
    buf_free(b)
end

(* A line of a document, one of eight. *)
fn line_text(n: natLt(8)): string =
    case+ n of
    | 0 =>
        "The renderer writes down what a frame draws before it touches a pixel; only bands that changed are painted."
    | 1 =>
        "    fun row_start{w,h,n:nat}{y:nat | y < h}(pf: MUL(h, w, n) | y: int(y), w: int(w)): int = y * w"
    | 2 => "- 3840 x 2160 pixels, four bytes each: 33 177 600 bytes for one frame (31,6 MiB)"
    | 3 => ""
    | 4 =>
        "İşlemciyle çizim: ğüşöçı ĞÜŞÖÇİ, \"tırnak\", (ayraç), köşe [bağlantı](sayfa.md) ve `kod`."
    | 5 => "## Heading: shades, borders & shadows"
    | 6 => "Ελληνικά, кириллица, naïve façade — em dash – en dash … 100 % €"
    | _ => "| column | another | 1.024 | 65.536 |"

fn line_color(n: natLt(8)): uint =
    case+ n of
    | 1 => col_code()
    | 4 => col_link()
    | 5 => col_heading()
    | 6 => col_quote()
    | _ => col_text()

(* ---- The scenes ---- *)

fn scene_flat(r: !Rend, w: PxPos, h: PxPos): void = let
    val () = rend_rect(r, 0, 0, 240, h, 0x1A1A1CFFu)
    val () = rend_rect(r, 240, 0, 1, h, 0x2C2D30FFu)
    val () = rend_rect(r, 260, 20, 100, 60, 0xFF0000FFu)
    val () = rend_rect(r, 360, 20, 100, 60, 0x00FF00FFu)
    val () = rend_rect(r, 260, 80, 200, 1, 0x0000FFFFu)
    val () = rend_rect(r, 500, 90, ~30, ~40, 0xE3E3E3FFu)
    val () = rend_rect(r, w - 40, h - 30, 80, 60, 0x4E86E4FFu)
    val () = rend_rect(r, ~50, h - 20, 100, 100, 0x5C93EDFFu)

    (* edges between pixels, and quads that share them *)
    fn part(r: !Rend, x: double, y: double, w: double, h: double, c: uint): void =
        rend_quad_pixels(r, tex_none(), ShadeSolid(), x, y, w, h, 0.0, 0.0, 1.0, 1.0, c)

    val () = part(r, 300.5, 150.5, 40.25, 30.5, 0xFFFFFFFFu)
    val () = part(r, 340.75, 150.5, 40.0, 30.5, 0xC0C000FFu)
    val () = part(r, 300.5, 181.0, 80.25, 10.499, 0x00C0C0FFu)
    val () = part(r, 400.4999, 150.5001, 0.9, 0.9, 0xFFFFFFFFu)
    val () = part(r, 410.1, 150.2, 0.3, 30.0, 0xFFFFFFFFu)
    val () = part(r, 420.0, 170.0, ~7.75, ~9.25, 0xFF00FFFFu)
in
end

fun gradient_steps{i:nat | i <= 12} .<12-i>. (r: !Rend, i: int(i)): void =
    if i < 12 then let
        val () = rend_rect_grad(r, 20 + i * 80, 20, 70, 3 + i * 31, 0x102040FFu, 0xF0A060FFu)
        val () = rend_rect_grad(r, 20 + i * 80, 400, 70, 40 + i * 7, 0xC0C4C8FFu, 0x122A55FFu)
    in
        gradient_steps(r, i + 1)
    end else
        ()

(* Every alpha over every alpha, in steps of 17: two layers over the ground. *)
fun alpha_steps{i:nat | i <= 16} .<16-i>. (r: !Rend, i: int(i)): void =
    if i < 16 then let
        val a = g0int2uint_int_uint(i * 17)
        val () = rend_rect(r, 20 + i * 60, 20, 58, 300, 0xFFFFFF00u lor a)
        val () = rend_rect(r, 20, 30 + i * 18, 960, 16, 0x3060C000u lor a)
    in
        alpha_steps(r, i + 1)
    end else
        ()

fn scene_alpha(r: !Rend): void = let
    val () = alpha_steps(r, 0)
    val () = rend_rect(r, 0, 350, 500, 200, 0xE3E3E3FFu)
    val () = rend_rect(r, 100, 370, 300, 100, 0x122A5548u)
    val () = rend_rect(r, 150, 390, 300, 100, 0x2D5BB048u)
    val () = rend_rect(r, 200, 410, 300, 100, 0x5C93ED70u)
in
end

(* Up to eighteen see-through layers on one pixel, and gradients whose alpha runs too. Every layer
   rounds once, so what the card's own rounding is off adds up here. *)
fun stacked_steps{i:nat | i <= 16} .<16-i>. (r: !Rend, i: int(i)): void =
    if i < 16 then let
        val a = g0int2uint_int_uint(i * 17)
        val () = rend_rect(r, 20 + i * 60, 20, 58, 300, 0xFFFFFF00u lor a)
        val () = rend_rect(r, 20, 40 + i * 16, 960, 14, 0x3060C000u lor a)
        val () = rend_rect(r, 50 + i * 40, 60 + i * 9, 200, 90, 0xC0402000u lor (a >> 1))
        val () = rend_rect_grad(r, 20 + i * 60, 400, 50, 40 + i * 7, 0xFFFFFF00u, 0x4E86E4FFu)
    in
        stacked_steps(r, i + 1)
    end else
        ()

fun text_lines{n:nat | n <= 40}{i:nat | i <= n} .<n-i>. (
    r: !Rend,
    t: !SceneTools,
    n: int(n),
    i: int(i),
    x: natLte(4000),
    y: natLte(4000),
    step: natLte(100)
): void =
    if i < n then let
        val (_ | down) = arith_mul_bounded{40,100}(i, step)
        val () = say(r, t, x, y + down, line_text(i % 8), line_color(i % 8))
    in
        text_lines(r, t, n, i + 1, x, y, step)
    end else
        ()

fn scene_text(r: !Rend, t: !SceneTools): void = let
    val () = font_set_px(t.font, 16)
    val () = text_lines(r, t, 16, 0, 20, 10, 24)
    val () = rend_rect(r, 560, 0, 540, 300, 0xF4F4F4FFu)
    val () = say(r, t, 570, 10, "Dark on light: 0123456789 ABCDEFGHIJKLMNOPQRSTUVWXYZ", 0x202020FFu)
    val () = say(r, t, 570, 40, "Half seen: abcdefghijklmnopqrstuvwxyz", 0x20202080u)
    val () = say(r, t, 570, 70, "Faint: the numbers of the lines 1 2 3", 0x8E909648u)
    val () = font_set_px(t.font, 12)
    val () = say(r, t, 570, 100, "Twelve pixels: status bar, tabs and menus", 0x122A55FFu)
    val () = font_set_px(t.font, 31)
    val () = say(r, t, 570, 130, "Thirty-one: Heading ĞÜŞ", 0x3370F0FFu)
    val () = font_set_px(t.font, 16)
    val () = say_scaled(r, t, 20, 420, "Scaled by three halves: a heading", col_heading(), 3, 2)
    val () = say_scaled(r, t, 20, 460, "Scaled by five quarters: another one", col_heading(), 5, 4)
    val () = say_scaled(r, t, 20, 500, "Scaled by three quarters: a note", col_muted(), 3, 4)
in
end

(* The atlas itself, larger and smaller than it is. *)
fn scene_filtered(r: !Rend, t: !SceneTools): void = let
    val () = font_set_px(t.font, 16)
    val () = say(r, t, 20, 600, "Filled first: what the atlas holds here", col_text())
    val atlas = font_tex(t.font)
    val () = rend_quad_pixels(
        r,
        atlas,
        ShadeAlpha(),
        20.0,
        20.0,
        700.0,
        120.0,
        0.0,
        0.0,
        0.25,
        0.046875,
        col_text()
    )
    val () = rend_quad_pixels(
        r,
        atlas,
        ShadeAlpha(),
        20.3,
        160.7,
        333.3,
        77.7,
        0.0,
        0.0,
        0.5,
        0.125,
        0x5C93ED90u
    )
    val () = picture(r, t, 400.0, 160.0, 48.0, 32.0, 0xFFFFFFFFu)
    val () = picture(r, t, 460.0, 160.0, 48.0, 32.0, 0xFF8040C0u)
    val () = picture(r, t, 520.0, 160.0, 480.0, 320.0, 0xFFFFFFFFu)
    val () = picture(r, t, 400.0, 210.0, 31.0, 21.0, 0xFFFFFFFFu)
    val () = picture(r, t, 400.5, 240.25, 100.0, 70.0, 0xFFFFFFFFu)
    val () = picture(r, t, 400.0, 330.0, 17.0, 90.0, 0xFFFFFF80u)
    val () = picture(r, t, 100.0, 300.0, ~60.0, 40.0, 0xFFFFFFFFu)
in
end

fn scene_round(r: !Rend): void = let
    val () = rend_rect(r, 560, 0, 540, 720, 0x606468FFu)
    val () = rend_rrect(r, 20, 20, 200, 120, 12, 0x28292EFFu)
    val () = rend_rrect(r, 240, 20, 121, 121, 200, 0x4E86E4FFu)
    val () = rend_rrect(r, 380, 20, 16, 120, 8, 0xFFFFFF60u)
    val () = rend_rrect_ex(
        r,
        20,
        160,
        200,
        120,
        12,
        12,
        12,
        12,
        0x28292EFFu,
        0x28292EFFu,
        1,
        0x4E86E4FFu,
        1
    )
    val () = rend_rrect_ex(
        r,
        240,
        160,
        200,
        120,
        0,
        40,
        5,
        90,
        0xFF4020FFu,
        0x2040FFFFu,
        6,
        0xFFFFFF90u,
        1
    )
    val () =
        rend_rrect_ex(r, 40, 330, 300, 200, 10, 10, 10, 10, 0x00000090u, 0x00000090u, 0, 0u, 24)
    val () = rend_rrect_ex(
        r,
        40,
        326,
        300,
        200,
        10,
        10,
        10,
        10,
        0x1A1A1CF4u,
        0x1A1A1CF4u,
        1,
        0x2C2D30FFu,
        1
    )
    val () =
        rend_rrect_ex(r, 600, 60, 300, 200, 10, 10, 10, 10, 0x00000090u, 0x00000040u, 0, 0u, 40)
    val () = rend_rrect_ex(
        r,
        600,
        56,
        300,
        200,
        10,
        10,
        10,
        10,
        0xF4F4F4FFu,
        0xC0C4C8FFu,
        2,
        0x122A55FFu,
        1
    )
    val () =
        rend_rrect_ex(r, 620, 320, 90, 60, 6, 6, 6, 6, 0xFFFFFF00u, 0xFFFFFF00u, 2, 0xFFFFFFFFu, 1)
    val () = rend_rrect_ex(
        r,
        1040,
        600,
        200,
        200,
        30,
        30,
        30,
        30,
        0x5C93ED70u,
        0x5C93ED70u,
        3,
        0xFFFFFFFFu,
        3
    )
in
end

fn scene_clip(r: !Rend, t: !SceneTools): void = let
    val () = font_set_px(t.font, 16)
    val (outer | whole) = rend_clip_push(r, 100, 60, 500, 300)
    val () = rend_rect(r, 0, 0, 2000, 2000, 0x202023FFu)
    val () = text_lines(r, t, 14, 0, 90, 50, 25)
    val (inner | parent) = rend_clip_push(r, 300, 100, 1000, 77)
    val () = rend_rect(r, 0, 0, 2000, 2000, 0x122A55FFu)
    val () = say(r, t, 250, 90, "cut on every side of the clip in the clip", 0xFFFFFFFFu)
    val () = say(r, t, 250, 165, "cut on every side of the clip in the clip", 0xFFFFFFFFu)
    val () = rend_rrect_ex(
        r,
        280,
        110,
        200,
        200,
        30,
        30,
        30,
        30,
        0xFF402080u,
        0xFF402080u,
        4,
        0xFFFFFFFFu,
        1
    )
    val () = picture(r, t, 540.0, 90.0, 96.0, 64.0, 0xFFFFFFFFu)
    val () = rend_clip_pop(inner | r, parent)
    val () = rend_rrect_ex(r, 150, 250, 100, 100, 9, 9, 9, 9, 0x000000A0u, 0x000000A0u, 0, 0u, 30)
    val () = rend_clip_pop(outer | r, whole)
in
    say(r, t, 100, 400, "outside again", col_text())
end

(* ---- A screen of the program: bars, tabs, a file tree, a note with line numbers and a scroll bar ---- *)

fun tree_rows{n:nat | n <= 200}{i:nat | i <= n} .<n-i>. (
    r: !Rend,
    t: !SceneTools,
    n: int(n),
    i: int(i)
): void =
    if i < n then let
        val y = 80 + i * 26
        val () =
            if i % 9 = 0 then
                say(r, t, 16, y, "v folder of notes", col_muted())
            else
                say(r, t, 34, y, "a note by its name", col_text())
    in
        tree_rows(r, t, n, i + 1)
    end else
        ()

(* Row i of the note is its line from + i; the edited line has one more word. *)
fun note_rows{n:nat | n <= 200}{i:nat | i <= n} .<n-i>. (
    r: !Rend,
    t: !SceneTools,
    n: int(n),
    i: int(i),
    from: natLte(100000),
    off: natLt(24),
    edited: natLte(200000),
    word: string
): void =
    if i < n then let
        val y = 80 + i * 24 - off
        val line = from + i
        val c = line_color(line % 8)
        val () = say(r, t, 270, y, "128", col_gutter_faint())
        val () =
            if line % 8 = 1 then
                rend_rect(r, 310, y, 900, 24, col_codebg())
            else
                ()
        val () = say(r, t, 320, y, line_text(line % 8), c)
        val () =
            if line = edited then
                say(r, t, 1000, y, word, col_text())
            else
                ()
    in
        note_rows(r, t, n, i + 1, from, off, edited, word)
    end else
        ()

typedef NoteView = @{
    from = natLte(100000),
    off = natLt(24),
    edited = natLte(200000),
    word = string
}

fn scene_document(r: !Rend, t: !SceneTools, w: PxPos, h: PxPos, v: NoteView): void = let
    val rows = min(200, h / 24)
    val () = font_set_px(t.font, 16)
    val () = rend_rect(r, 0, 0, w, h, col_bg())
    val () = rend_rect(r, 0, 0, w, 36, col_bar())
    val () = rend_rect(r, 0, 36, 260, h, col_side())
    val () = rend_rect(r, 260, 36, 1, h, col_line())
    val () = say(r, t, 16, 9, "vault", col_text())
    val () = rend_rrect(r, 270, 6, 180, 30, 6, col_surface())
    val () = say(r, t, 282, 11, "note.md", col_text())
    val (open_pf | whole) = rend_clip_push(r, 0, 70, 260, h)
    val () = tree_rows(r, t, rows, 0)
    val () = rend_clip_pop(open_pf | r, whole)
    val (open_pf | whole) = rend_clip_push(r, 261, 70, w, h)
    val () = rend_rect(r, 261, 80 + 5 * 24, w, 24, col_sel())
    val () = note_rows(r, t, rows, 0, v.from, v.off, v.edited, v.word)
    val () = rend_clip_pop(open_pf | r, whole)
    val () = rend_rrect(r, w - 12, 90 + v.from % 100, 8, 120, 4, 0x8E909648u)
    val () = rend_rect(r, 0, h - 26, w, 26, col_bar())
in
    say(r, t, 12, h - 22, "Ln 128, Col 9    UTF-8    Markdown", col_muted())
end

(* An open menu over the note, as the program draws one: the frame is captured, blurred behind the
   menu, and dimmed. *)
fn overlay(r: !Rend, t: !SceneTools, w: PxPos, h: PxPos): void = let
    val () = rend_capture(r)
    val () = rend_blur_rect(r, 0, 0, w, h, 8)
    val () = rend_rect(r, 0, 0, w, h, 0x00000050u)
    val () =
        rend_rrect_ex(r, 300, 120, 500, 300, 10, 10, 10, 10, 0x00000090u, 0x00000090u, 0, 0u, 24)
    val () = rend_rrect_ex(
        r,
        300,
        120,
        500,
        300,
        10,
        10,
        10,
        10,
        col_menu(),
        col_menu(),
        1,
        col_line(),
        1
    )
in
    text_lines(r, t, 8, 0, 320, 140, 30)
end

fn scene_blur(r: !Rend, t: !SceneTools, w: PxPos, h: PxPos): void = let
    val v = @{from = 3, off = 7, edited = 200000, word = ""}: NoteView
    val () = scene_document(r, t, w, h, v)
    val () = picture(r, t, 700.0, 300.0, 300.0, 200.0, 0xFFFFFFFFu)
    val () = overlay(r, t, w, h)
    val () = rend_blur_rect(r, 820, 500, 200, 150, 6)
in
    rend_rrect_ex(r, 820, 500, 200, 150, 8, 8, 8, 8, 0x1A1A1C80u, 0x1A1A1C80u, 1, col_line(), 1)
end

#define SCENES 10

typedef SceneNumber = natLt(SCENES)

(* How many levels a channel may be away from OpenGL's: one where colours are laid over each other, two
   where the card interpolates or filters. SceneTold is only told: Mesa's software renderer is itself up
   to two levels away from the exact blend there, which the processor's picture is on every pixel. *)
datatype SceneJudge =
    | SceneWithinOne
    | SceneWithinTwo
    | SceneTold

fn scene_name(n: SceneNumber): string =
    case+ n of
    | 0 => "flat"
    | 1 => "gradient"
    | 2 => "alpha"
    | 3 => "text"
    | 4 => "filtered"
    | 5 => "round"
    | 6 => "clip"
    | 7 => "document"
    | 8 => "blur"
    | _ => "stacked"

fn scene_judge(n: SceneNumber): SceneJudge =
    case+ n of
    | 0 => SceneWithinOne()
    | 1 => SceneWithinOne()
    | 2 => SceneWithinOne()
    | 3 => SceneWithinOne()
    | 4 => SceneWithinTwo()
    | 5 => SceneWithinTwo()
    | 6 => SceneWithinTwo()
    | 7 => SceneWithinOne()
    | 8 => SceneWithinTwo()
    | _ => SceneTold()

fn judge_name(j: SceneJudge): string =
    case+ j of
    | SceneWithinOne() => "1"
    | SceneWithinTwo() => "2"
    | SceneTold() => "none"

(* The line both runners write for a scene. *)
fn scene_told(n: SceneNumber): void =
    println!("scene=", scene_name(n), " limit=", judge_name(scene_judge(n)))

fn scene_draw(r: !Rend, t: !SceneTools, w: PxPos, h: PxPos, n: SceneNumber): void = let
    val () = rend_begin(r, w, h)
    val () =
        case+ n of
        | 0 => scene_flat(r, w, h)
        | 1 => gradient_steps(r, 0)
        | 2 => scene_alpha(r)
        | 3 => scene_text(r, t)
        | 4 => scene_filtered(r, t)
        | 5 => scene_round(r)
        | 6 => scene_clip(r, t)
        | 7 => scene_document(r, t, w, h, @{from = 0, off = 0, edited = 3, word = "edited"})
        | 8 => scene_blur(r, t, w, h)
        | _ => stacked_steps(r, 0)
in
    rend_flush(r)
end

fn text_ready(started: FontTextEnable): bool =
    case+ started of
    | ~FontTextEnabled() => true
    | ~FontTextAlreadyEnabled() => true
    | ~FontTextAssetsFailed(_) => false

(* The program's own face and text engine; the tables of the engine are in the two directories. *)
fn tools_open(r: !Rend, generated: string, source: string): SceneTools = let
    val font = font_open()
    val taken = face_taken(font_load_embedded_default(font))
    val ready = text_ready(font_text_enable(font, @{generated = generated, source = source}))
    val () = println!("event=scene_text face=", taken, " engine=", ready)
in
    @{font = font, picture = picture_open(r)}
end

fn tools_close(r: !Rend, t: SceneTools): void = let
    val () = rend_tex_free(r, t.picture)
in
    font_free(t.font)
end

#endif
