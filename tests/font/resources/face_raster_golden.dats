(* Glyph fallback fingerprint: font_glyph (a code point drawn through the character maps) with the
   faces beside the primary loaded one by one, so every step of the order primary, fallback, symbol,
   emoji, empty cell, .notdef is taken. Each line holds the metrics of the glyph and its atlas
   pixels. A face file is also refused by each slot (missing file, no font file), and the state a load
   resets is printed: the atlas pen, the texture, the noted source paths.
   Needs a display. Arguments: the primary, fallback, symbol and emoji face files, a file that is no
   font. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "os/fs.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
#include "support/test_font_files.hats"
staload "data_font/atlas/font_glyph.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_font/private/font_storage.sats"

fun pixel(f: !Font, x: int, y: int): int = let
    val xi = airlock_int(x)
    and yi = airlock_int(y)
in
    if xi < 0 then
        ~1
    else if xi >= 1024 then
        ~1
    else if yi < 0 then
        ~1
    else if yi >= 1024 then
        ~1
    else
        atlas_get(f, xi, yi)
end

fun print_row{r:nat} .<r>. (left: int(r), f: !Font, x: int, y: int): void =
    if left = 0 then
        ()
    else let
        val () = print!(" ", pixel(f, x, y))
    in
        print_row(left - 1, f, x + 1, y)
    end

fun print_box{r,w:nat} .<r>. (left: int(r), f: !Font, w: int(w), x: int, y: int): void =
    if left = 0 then
        ()
    else let
        val () = print!(" |")
        val () = print_row(w, f, x, y)
    in
        print_box(left - 1, f, w, x, y + 1)
    end

(* gid= names the record for golden_check.py: the code point. *)
fun print_glyph(f: !Font, r: !Rend, cp: UnicodeScalar): void = let
    var g: gmet = @{ax = 0, bx = 0, top = 0, bw = 0, bh = 0, x0 = 0, y0 = 0, ok = Off()}
    val () = font_glyph(f, r, cp, g)
    val w = airlock_int(g.bw)
    and h = airlock_int(g.bh)
    val () = print!("gid=", cp, " ax=", g.ax, " bx=", g.bx, " top=", g.top, " box=", w, "x", h)
    val () = print!(" at=", g.x0, ",", g.y0, " ok=", is_on(g.ok), " px")
    val () =
        if w < 0 then
            ()
        else if h < 0 then
            ()
        else
            print_box(h, f, w, g.x0, g.y0)
in
    print_newline()
end

fun print_range{n,c:nat | c + n <= 1114112} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    cp: int(c)
): void =
    if left = 0 then
        ()
    else let
        val () = print_glyph(f, r, cp)
    in
        print_range(left - 1, f, r, cp + 1)
    end

(* A noted path by its length beside the primary argument's, which no checkout location changes. *)
fun print_path(path: !Buf): void = let
    val n = buf_len(path)
in
    if n = 0 then
        print!(" none")
    else (
        case+ strlen_of(c_argv(1)) of
        | ~StrlenFits(k) => print!(" ", n - k)
        | ~StrlenTooLong() => print!(" none")
    )
end

fun print_paths(f: !Font): void = let
    var primary = buf_make(64)
    var fallback = buf_make(64)
    val () = font_source_paths(f, primary, fallback)
    val () = print!(" paths")
    val () = print_path(primary)
    val () = print_path(fallback)
    val () = print_newline()
    val () = buf_free(primary)
in
    buf_free(fallback)
end

fun print_state(f: !Font, step: string, used: bool): void = let
    val () = println!("section ", step)
    val () = print!("loaded=", used, " has=", font_has_fb(f), ",", font_has_sy(f), ",")
    val () = print!(font_has_em(f), " pen=", font_get_pen_x(f), ",", font_get_pen_y(f), ",")
    val () =
        print!(font_get_row_h(f), " tex=", (if font_tex(f) = 0u then "none" else "set"): string)
in
    print_paths(f)
end

(* A control, the tab, the space and letters; Arabic letters; arrows; emoticons; no face's. *)
fun print_step(f: !Font, r: !Rend, step: string, used: bool): void = let
    val () = print_state(f, step, used)
    val () = print_range(2, f, r, 8)
    val () = print_range(40, f, r, 32)
    val () = print_range(24, f, r, 1570)
    val () = print_range(40, f, r, 8592)
    val () = print_range(24, f, r, 9728)
    val () = print_range(16, f, r, 128512)
in
    print_range(1, f, r, 1114111)
end

fun print_refused(f: !Font, step: string, missing: bool, other: bool): void = let
    val () = println!("refused ", step, " missing=", missing, " no_font=", other)
in
    print_state(f, step, false)
end

fun dump(f: !Font, r: !Rend): void = let
    val () = print_step(f, r, "no_face", false)
    val primary = font_use_file(f, c_argv(1))
    val () = font_set_px(f, 14)
    val () = print_step(f, r, "primary", primary)
    val emoji = font_use_emoji_file(f, c_argv(4))
    val () = print_step(f, r, "emoji", emoji)
    val missing = font_use_emoji_file(f, "/nonexistent/face.ttf")
    val other = font_use_emoji_file(f, c_argv(5))
    val () = print_refused(f, "emoji_refused", missing, other)
    val symbol = font_use_symbol_file(f, c_argv(3))
    val () = print_step(f, r, "symbol", symbol)
    val missing = font_use_symbol_file(f, "/nonexistent/face.ttf")
    val other = font_use_symbol_file(f, c_argv(5))
    val () = print_refused(f, "symbol_refused", missing, other)
    val fallback = font_use_fallback_file(f, c_argv(2))
    val () = print_step(f, r, "fallback", fallback)
    val missing = font_use_fallback_file(f, "/nonexistent/face.ttf")
    val other = font_use_fallback_file(f, c_argv(5))
    val () = print_refused(f, "fallback_refused", missing, other)
    (* The symbol face also holds Arabic letters and emoticons: in the fallback slot it goes first. *)
    val replaced = font_use_fallback_file(f, c_argv(3))
in
    print_step(f, r, "fallback_replaced", replaced)
end

implement main0() =
    if ine(c_argc(), 6) then
        exit(2)
    else let
        val p = plat_open()
    in
        if not(plat_ok(p)) then let
            val () = plat_close(p)
        in
            exit(1)
        end else let
            val r = rend_open()
            val () = rend_begin(r, 640, 480)
            val f = font_open()
            val () = dump(f, r)
            val () = rend_flush(r)
            val () = font_free(f)
            val () = rend_close(r)
        in
            plat_close(p)
        end
    end
