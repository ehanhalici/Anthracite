(* Row by row, each kind of piece its own way: cpu_paint.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "gfx/draw_types.sats"
staload "gfx_cpu/cpu_ink.sats"
staload _ = "gfx_cpu/cpu_ink.dats"
staload "gfx_cpu/cpu_place.sats"
staload _ = "gfx_cpu/cpu_place.dats"
staload "gfx_cpu/cpu_rows.sats"
staload _ = "gfx_cpu/cpu_rows.dats"
staload "gfx_cpu/cpu_sampled.sats"
staload "gfx_cpu/cpu_round.sats"
staload "gfx_cpu/cpu_blur.sats"
staload "gfx_cpu/cpu_textures.sats"
staload "gfx_cpu/cpu_list.sats"
staload _ = "gfx_cpu/cpu_list.dats"
staload "gfx_cpu/cpu_paint.sats"

(* What the rows of every kind are painted on: the pixels x .. x + n of the rows a .. b of a frame of
   w x h, in storage of c pixels. *)
stadef FRAME(w:int,h:int,n:int,c:int) =
    0 < w && w <= PX_MAX && 0 < h && h <= PX_MAX && 0 <= n && n <= c && c <= PIXELS_MAX
stadef ON_FRAME(x:int,n:int,b:int,w:int,h:int) = 0 <= x && 0 <= n && x + n <= w && b <= h

fun fill_rows
    {w,h,k,c:int | FRAME(w,h,k,c)}
    {x,n,b:int | ON_FRAME(x,n,b,w,h)}
    {a:nat | a <= b}
    .<b-a>.
(
    pf: MUL(h, w, k) | frame: &(@[Pixel][c]),
    w: int(w),
    x: int(x),
    n: int(n),
    a: int(a),
    b: int(b),
    ink: Ink,
    seal: uint
):<!wrt> void =
    if a < b then let
        val () = run_paint(frame, row_start(pf | a, w) + x, n, ink, seal)
    in
        fill_rows(pf | frame, w, x, n, a + 1, b, ink, seal)
    end else
        ()

(* The colour of a row is that of its middle; down is where it lies between the two edges, less the
   half a texel a walk begins with. *)
fun gradient_rows
    {w,h,k,c:int | FRAME(w,h,k,c)}
    {x,n,b:int | ON_FRAME(x,n,b,w,h)}
    {o:nat}
    {a:nat | o <= a; a <= b}
    .<b-a>.
(
    pf: MUL(h, w, k) | frame: &(@[Pixel][c]),
    w: int(w),
    x: int(x),
    n: int(n),
    first: int(o),
    a: int(a),
    b: int(b),
    down: Walk,
    upper: Shares,
    lower: Shares,
    seal: uint
):<!wrt> void =
    if a < b then let
        val color = shares_between(upper, lower, walk_at(down, a - first) + 0.5)
        val ink = ink_of_shares(shares_multiplied(color))
        val () = run_paint(frame, row_start(pf | a, w) + x, n, ink, seal)
    in
        gradient_rows(pf | frame, w, x, n, first, a + 1, b, down, upper, lower, seal)
    end else
        ()

(* ---- Coverage ---- *)

(* A glyph drawn where its texels fall on whole pixels: row t of the texture on row a of the frame. *)
fun glyph_rows
    {w,h,k,c:int | FRAME(w,h,k,c)}
    {x,n,b:int | ON_FRAME(x,n,b,w,h)}
    {l:addr}
    {tw,th,e:nat | tw <= PX_MAX; th <= PX_MAX; e <= SZ_MAX}
    {s,t:nat | s + n <= tw}
    {a:nat | a <= b; t + (b - a) <= th}
    .<b-a>.
(
    pf: MUL(h, w, k), of_texture: MUL(th, tw, e) | frame: &(@[Pixel][c]),
    w: int(w),
    x: int(x),
    n: int(n),
    a: int(a),
    b: int(b),
    texels: !arrayptr(byte, l, e),
    tw: int(tw),
    s: int(s),
    t: int(t),
    color: Pixel,
    seal: uint
):<!wrt> void =
    if a < b then let
        val row = row_start(pf | a, w) + x
        val from = row_start(of_texture | t, tw) + s
        val () =
            if color >= PIXEL_SEAL then
                run_cover(frame, row, texels, from, n, color, seal)
            else
                run_cover_thin(frame, row, texels, from, n, color, seal)
    in
        glyph_rows(pf, of_texture | frame, w, x, n, a + 1, b, texels, tw, s, t + 1, color, seal)
    end else
        ()

fun cover_rows
    {w,h,k,c:int | FRAME(w,h,k,c)}
    {x,n,b:int | ON_FRAME(x,n,b,w,h)}
    {l:addr}
    {tw,th,e:pos | tw <= PX_MAX; th <= PX_MAX; e <= SZ_MAX}
    {o:nat}
    {a:nat | o <= a; a <= b}
    .<b-a>.
(
    pf: MUL(h, w, k), of_texture: MUL(th, tw, e) | frame: &(@[Pixel][c]),
    w: int(w),
    x: int(x),
    n: int(n),
    first: int(o),
    a: int(a),
    b: int(b),
    texels: !arrayptr(byte, l, e),
    tw: int(tw),
    th: int(th),
    p: Piece,
    seal: uint
):<!wrt> void =
    if a < b then let
        val row = row_start(pf | a, w) + x
        val down = walk_at(p.down, a - first)
        val () = run_cover_between(
            of_texture | frame,
            row,
            n,
            texels,
            tw,
            th,
            p.across,
            down,
            p.color,
            seal
        )
    in
        cover_rows(pf, of_texture | frame, w, x, n, first, a + 1, b, texels, tw, th, p, seal)
    end else
        ()

(* ---- Pictures ---- *)

fun picture_rows
    {w,h,k,c:int | FRAME(w,h,k,c)}
    {x,n,b:int | ON_FRAME(x,n,b,w,h)}
    {l:addr}
    {tw,th,e:nat | tw <= PX_MAX; th <= PX_MAX; e <= PIXELS_MAX}
    {s,t:nat | s + n <= tw}
    {a:nat | a <= b; t + (b - a) <= th}
    .<b-a>.
(
    pf: MUL(h, w, k), of_texture: MUL(th, tw, e) | frame: &(@[Pixel][c]),
    w: int(w),
    x: int(x),
    n: int(n),
    a: int(a),
    b: int(b),
    texels: !arrayptr(Pixel, l, e),
    tw: int(tw),
    s: int(s),
    t: int(t),
    seal: uint
):<!wrt> void =
    if a < b then let
        val from = row_start(of_texture | t, tw) + s
        val () = run_picture(frame, row_start(pf | a, w) + x, texels, from, n, seal)
    in
        picture_rows(pf, of_texture | frame, w, x, n, a + 1, b, texels, tw, s, t + 1, seal)
    end else
        ()

fun picture_rows_between
    {w,h,k,c:int | FRAME(w,h,k,c)}
    {x,n,b:int | ON_FRAME(x,n,b,w,h)}
    {l:addr}
    {tw,th,e:pos | tw <= PX_MAX; th <= PX_MAX; e <= PIXELS_MAX}
    {o:nat}
    {a:nat | o <= a; a <= b}
    .<b-a>.
(
    pf: MUL(h, w, k), of_texture: MUL(th, tw, e) | frame: &(@[Pixel][c]),
    w: int(w),
    x: int(x),
    n: int(n),
    first: int(o),
    a: int(a),
    b: int(b),
    texels: !arrayptr(Pixel, l, e),
    tw: int(tw),
    th: int(th),
    p: Piece,
    seal: uint
):<!wrt> void =
    if a < b then let
        val row = row_start(pf | a, w) + x
        val down = walk_at(p.down, a - first)
        val () = run_picture_between(
            of_texture | frame,
            row,
            n,
            texels,
            tw,
            th,
            p.across,
            down,
            p.color,
            seal
        )
    in
        picture_rows_between(
            pf, of_texture | frame,
            w,
            x,
            n,
            first,
            a + 1,
            b,
            texels,
            tw,
            th,
            p,
            seal
        )
    end else
        ()

(* ---- Round rectangles ---- *)

fun round_rows
    {w,h,k,c:int | FRAME(w,h,k,c)}
    {x,n,b:int | ON_FRAME(x,n,b,w,h)}
    {a:nat | a <= b}
    .<b-a>.
(
    pf: MUL(h, w, k) | frame: &(@[Pixel][c]),
    w: int(w),
    x: int(x),
    n: int(n),
    a: int(a),
    b: int(b),
    plan: RoundPlan,
    seal: uint
):<!wrt> void =
    if a < b then let
        val () = round_row(frame, row_start(pf | a, w), w, a, x, x + n, plan, seal)
    in
        round_rows(pf | frame, w, x, n, a + 1, b, plan, seal)
    end else
        ()

(* ---- One piece ---- *)

(* The texel under the first pixel of a box of n x rows that takes whole texels both ways, all of them
   in the texture; ~1 when it does not. *)
typedef FirstTexel(n:int,rows:int,tw:int,th:int) =
    [s,t:int | s == ~1 || (0 <= s && s + n <= tw && 0 <= t && t + rows <= th)] @(int(s), int(t))

fn first_texel{n,rows,tw,th:pos | n <= PX_MAX; rows <= PX_MAX; tw <= PX_MAX; th <= PX_MAX}(
    p: Piece,
    n: int(n),
    rows: int(rows),
    tw: int(tw),
    th: int(th)
):<> FirstTexel(n, rows, tw, th) = let
    val s = walk_start(p.across, n, tw)
    val t = walk_start(p.down, rows, th)
in
    if t < 0 then @(~1, 0) else @(s, t)
end

(* The texture in front on the rows a .. b of a piece whose box goes from row o to row f: texel by texel
   where they fall on whole pixels. *)
fn texture_paint
    {w,h,k,c:int | FRAME(w,h,k,c)}
    {x,n,b:int | ON_FRAME(x,n,b,w,h)}
    {o,a,f:nat | 0 < n; o <= a; a < b; b <= f; f <= PX_MAX}
(
    pf: MUL(h, w, k) | frame: &(@[Pixel][c]),
    w: int(w),
    x: int(x),
    n: int(n),
    o: int(o),
    a: int(a),
    b: int(b),
    f: int(f),
    shelf: !Shelf,
    p: Piece,
    seal: uint
):<!wrt> void =
    case+ shelf of
    | SHELF_END() => ()
    | SHELF_COVER(tf | _, _, tw, th, _, texels, _) => let
            prval () = mul_pos_pos_pos(tf)
            val @(s, t) = first_texel(p, n, f - o, tw, th)
        in
            if s < 0 then
                cover_rows(pf, tf | frame, w, x, n, o, a, b, texels, tw, th, p, seal)
            else let
                val t = t + (a - o)
            in
                glyph_rows(pf, tf | frame, w, x, n, a, b, texels, tw, s, t, p.color, seal)
            end
        end
    | SHELF_PICTURE(tf | _, _, tw, th, _, texels, _) => let
            prval () = mul_pos_pos_pos(tf)
            val @(s, t) = first_texel(p, n, f - o, tw, th)
        in
            if s < 0 then
                picture_rows_between(pf, tf | frame, w, x, n, o, a, b, texels, tw, th, p, seal)
            else if p.color <> PIXEL_WHITE then
                picture_rows_between(pf, tf | frame, w, x, n, o, a, b, texels, tw, th, p, seal)
            else
                picture_rows(pf, tf | frame, w, x, n, a, b, texels, tw, s, t + (a - o), seal)
        end

fn piece_paint
    {w,h,k,c:int | FRAME(w,h,k,c)}
    {x,n,b:int | ON_FRAME(x,n,b,w,h)}
    {o,a,f:nat | 0 < n; o <= a; a < b; b <= f; f <= PX_MAX}
    {m:nat}
(
    pf: MUL(h, w, k) | frame: &(@[Pixel][c]),
    w: int(w),
    x: int(x),
    n: int(n),
    o: int(o),
    a: int(a),
    b: int(b),
    f: int(f),
    shapes: !Shapes(m),
    shelf: &Shelf >> _,
    copy: !Copy,
    p: Piece,
    seal: uint
):<!wrt> void =
    case+ p.kind of
    | PieceFill() => fill_rows(pf | frame, w, x, n, a, b, ink_of_pixel(p.color), seal)
    | PieceGradient() => let
            val upper = shares_of_pixel(p.color)
            val lower = shares_of_pixel(p.lower)
        in
            gradient_rows(pf | frame, w, x, n, o, a, b, p.down, upper, lower, seal)
        end
    | PieceCover() =>
        if shelf_raise(shelf, p.texture) then
            texture_paint(pf | frame, w, x, n, o, a, b, f, shelf, p, seal)
        else
            ()
    | PiecePicture() =>
        if shelf_raise(shelf, p.texture) then
            texture_paint(pf | frame, w, x, n, o, a, b, f, shelf, p, seal)
        else
            ()
    | PieceRound() => let
            val place = p.place
        in
            if place < listed_count(shapes) then let
                val plan = round_plan(listed_at<RoundShape>(shapes, place))
            in
                round_rows(pf | frame, w, x, n, a, b, plan, seal)
            end else
                ()
        end
    | PieceCapture() => ()
    | PieceBlur() => blur_rows(pf | frame, w, x, n, a, b, copy, piece_radius(p), seal)

fun each_paint
    {w,h,z,c:int | FRAME(w,h,z,c)}
    {k,m:nat}
    {j:nat | j <= k; j <= SZ_MAX}
    {y0,y1:nat | y0 <= y1; y1 <= h}
    {i:nat | i <= j}
    .<j-i>.
(
    pf: MUL(h, w, z) | frame: &(@[Pixel][c]),
    w: int(w),
    y0: int(y0),
    y1: int(y1),
    pieces: !Pieces(k),
    shapes: !Shapes(m),
    shelf: &Shelf >> _,
    copy: !Copy,
    i: int(i),
    j: int(j),
    seal: uint
):<!wrt> void =
    if i < j then let
        val p = listed_at<Piece>(pieces, i)
        val x = p.box.x0
        val o = p.box.y0
        val f = p.box.y1
        val n = min(p.box.x1, w) - x
        val a = max(o, y0)
        val b = min(f, y1)
        val () =
            if a < b then
                if n > 0 then
                    piece_paint(pf | frame, w, x, n, o, a, b, f, shapes, shelf, copy, p, seal)
                else
                    ()
            else
                ()
    in
        each_paint(pf | frame, w, y0, y1, pieces, shapes, shelf, copy, i + 1, j, seal)
    end else
        ()

(* Whether nothing painted before the piece shows on the rows y0 .. y1. *)
fn hides_all(p: Piece, w: PxPos, y0: PxNat, y1: PxNat):<> bool =
    case+ p.kind of
    | PieceFill() =>
        p.color >= PIXEL_SEAL
            andalso p.box.x0 = 0
            andalso p.box.x1 >= w
            andalso p.box.y0 <= y0
            andalso p.box.y1 >= y1
    | PieceGradient() => false
    | PieceCover() => false
    | PiecePicture() => false
    | PieceRound() => false
    | PieceCapture() => false
    | PieceBlur() => false

(* The last piece of i .. j that hides all before it, or the one known. *)
fun shown_from{k:nat}{j:nat | j <= k; j <= SZ_MAX}{i,s:nat | s <= i; i <= j} .<j-i>. (
    pieces: !Pieces(k),
    w: PxPos,
    y0: PxNat,
    y1: PxNat,
    i: int(i),
    j: int(j),
    known: int(s)
):<> [r:int | s <= r; r <= j] int(r) =
    if i < j then
        if hides_all(listed_at<Piece>(pieces, i), w, y0, y1) then
            shown_from(pieces, w, y0, y1, i + 1, j, i)
        else
            shown_from(pieces, w, y0, y1, i + 1, j, known)
    else
        known

implement pieces_paint(pf | frame, w, y0, y1, pieces, shapes, shelf, copy, i, j, seal) = let
    val from = shown_from(pieces, w, y0, y1, i, j, i)
in
    each_paint(pf | frame, w, y0, y1, pieces, shapes, shelf, copy, from, j, seal)
end
