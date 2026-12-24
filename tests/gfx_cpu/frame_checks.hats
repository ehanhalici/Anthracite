(* What the contracts of the processor's drawing look at: single pixels, whole frames, and the bands that
   changed. *)
#ifndef ANTHRACITE_TEST_FRAME_CHECKS_HATS
#define ANTHRACITE_TEST_FRAME_CHECKS_HATS

#include "support/test_errors.hats"
staload "gfx_cpu/cpu_rows.sats"
staload _ = "gfx_cpu/cpu_rows.dats"

(* The pixel at (x, y) of the frame; 0 beside it. *)
fn pixel_at(r: !Rend, x: PxNat, y: PxNat): Pixel = let
    val (size, pixels | frame) = frame_lend(r)
    val p = frame.pixels
    val found = (
        if x < frame.w then
            if y < frame.h then let
                val (row | b) = frame_row(size | y, frame.w)
                val (next | e) = frame_row(size | y + 1, frame.w)
                prval () = mul_isfun(mul_add_const{1}(row), next)
            in
                array_get_at_gint<Pixel>(!p, b + x)
            end else
                0u
        else
            0u
    ): Pixel
    val () = frame_return(pixels | r)
in
    found
end

(* The bands that changed after an age, the first one as bit 0; those past the 32nd are left out. *)
fun mask_from{l:addr}{c,h:int}{y:nat | y <= h; h <= PX_MAX} .<h-y>. (
    r: !RendLent(l, c, h),
    y: int(y),
    after: FrameAge,
    mask: uint
): uint = let
    val run = frame_changed(r, y, after)
    val a = run.first
    val b = min(run.last, a + BAND_ROWS)
in
    if a < b then let
        val band = a / BAND_ROWS
        val bit = (if band < 32 then 1u << band else 0u): uint
    in
        mask_from(r, b, after, mask lor bit)
    end else
        mask
end

(* The window has the frame. *)
fn frame_show(r: !Rend): void = let
    val (size, pixels | frame) = frame_lend(r)
    val () = frame_presented(r)
in
    frame_return(pixels | r)
end

fn frame_rows(r: !Rend): PxPos = let
    val (size, pixels | frame) = frame_lend(r)
    val rows = frame.h
    val () = frame_return(pixels | r)
in
    rows
end

(* The bands the frame changed since the last one looked at so. *)
fn changed_bands(r: !Rend): uint = let
    val (size, pixels | frame) = frame_lend(r)
    val mask = mask_from(r, 0, frame_presented_age(r), 0u)
    val () = frame_presented(r)
    val () = frame_return(pixels | r)
in
    mask
end

(* How many levels apart two channels are. *)
fn apart(a: uint, b: uint): uint = let
    val a = a land 255u
    val b = b land 255u
in
    if a > b then a - b else b - a
end

fn umax(a: uint, b: uint): uint = if a > b then a else b

fn pixels_apart(a: Pixel, b: Pixel): uint =
    umax(
        umax(apart(a, b), apart(a >> 8, b >> 8)),
        umax(apart(a >> 16, b >> 16), apart(a >> 24, b >> 24))
    )

(* The most two frames of the same size differ by in a channel; 255 when their sizes differ. *)
fun most_apart
    {k,m:nat | k <= PIXELS_MAX; m <= PIXELS_MAX}
    {n:nat | n <= k; n <= m}
    {i:nat | i <= n}
    .<n-i>.
(a: &(@[Pixel][k]), b: &(@[Pixel][m]), n: int(n), i: int(i), most: uint): uint =
    if i < n then let
        val d = pixels_apart(array_get_at_gint<Pixel>(a, i), array_get_at_gint<Pixel>(b, i))
    in
        most_apart(a, b, n, i + 1, umax(most, d))
    end else
        most

fn frames_apart(r: !Rend, s: !Rend): uint = let
    val (size1, pixels1 | one) = frame_lend(r)
    val (size2, pixels2 | two) = frame_lend(s)
    val p = one.pixels
    val q = two.pixels
    val most = (
        if one.w = two.w then
            if one.h = two.h then let
                val (end1 | n) = frame_row(size1 | one.h, one.w)
                val (end2 | m) = frame_row(size2 | two.h, two.w)
            in
                if n = m then
                    most_apart(!p, !q, n, 0, 0u)
                else
                    255u
            end else
                255u
        else
            255u
    ): uint
    val () = frame_return(pixels1 | r)
    val () = frame_return(pixels2 | s)
in
    most
end

(* What a case adds to the count of a run. *)
typedef Missed = natLte(1000000)

(* One failed check, named. *)
fn check(what: string, ok: bool): [x:nat | x <= 1] int(x) = let
    val () =
        if ok then
            ()
        else
            println!("event=check status=failed what=", what)
in
    test_miss(ok)
end

fn check_pixel(
    what: string,
    r: !Rend,
    x: PxNat,
    y: PxNat,
    wanted: Pixel
): [x:nat | x <= 1] int(x) = let
    val found = pixel_at(r, x, y)
    val () =
        if found = wanted then
            ()
        else
            println!(
                "event=pixel status=wrong what=",
                what,
                " x=",
                x,
                " y=",
                y,
                " found=",
                found,
                " wanted=",
                wanted
            )
in
    test_miss(found = wanted)
end

(* A pixel of the frame against one worked out some other way: none of its channels is more than most
   levels away. Tells the first few that are. *)
typedef WrongPixels = natLte(1000)

typedef PixelAt = (PxNat, PxNat) -<cloref1> Pixel

fun row_against
    {c:nat | c <= PIXELS_MAX}
    {b,w:nat | b + w <= c; w <= PX_MAX}
    {x1:nat | x1 <= w}
    {x:nat | x <= x1}
    .<x1-x>.
(
    what: string,
    pixels: &(@[Pixel][c]),
    b: int(b),
    w: int(w),
    y: PxNat,
    x: int(x),
    x1: int(x1),
    most: uint,
    wanted: PixelAt,
    wrong: WrongPixels
): WrongPixels =
    if x < x1 then let
        val found = array_get_at_gint<Pixel>(pixels, b + x)
        val want = wanted(x, y)
        val near = pixels_apart(found, want) <= most
        val () =
            if near then
                ()
            else if wrong < 4 then
                println!(
                    "event=pixel status=wrong what=",
                    what,
                    " x=",
                    x,
                    " y=",
                    y,
                    " found=",
                    found,
                    " wanted=",
                    want
                )
            else
                ()
        val wrong = (if near then wrong else min(wrong + 1, 1000)): WrongPixels
    in
        row_against(what, pixels, b, w, y, x + 1, x1, most, wanted, wrong)
    end else
        wrong

fun rows_against
    {c,n:nat | n <= c; c <= PIXELS_MAX}
    {w,h:nat | w <= PX_MAX; h <= PX_MAX}
    {x0,x1,y1:nat | x0 <= x1; x1 <= w; y1 <= h}
    {y:nat | y <= y1}
    .<y1-y>.
(
    pf: MUL(h, w, n) | what: string,
    pixels: &(@[Pixel][c]),
    w: int(w),
    x0: int(x0),
    x1: int(x1),
    y: int(y),
    y1: int(y1),
    most: uint,
    wanted: PixelAt,
    wrong: WrongPixels
): WrongPixels =
    if y < y1 then let
        val wrong =
            row_against(what, pixels, row_start(pf | y, w), w, y, x0, x1, most, wanted, wrong)
    in
        rows_against(pf | what, pixels, w, x0, x1, y + 1, y1, most, wanted, wrong)
    end else
        wrong

(* The pixels x0 .. x1 of the rows y0 .. y1: how many are wrong. *)
fn box_against(
    what: string,
    r: !Rend,
    x0: PxNat,
    y0: PxNat,
    x1: PxNat,
    y1: PxNat,
    most: uint,
    wanted: PixelAt
): WrongPixels = let
    val (size, pixels | frame) = frame_lend(r)
    val p = frame.pixels
    val x1 = min(x1, frame.w)
    val y1 = min(y1, frame.h)
    val wrong =
        rows_against(size | what, !p, frame.w, min(x0, x1), x1, min(y0, y1), y1, most, wanted, 0)
    val () = frame_return(pixels | r)
    val () =
        if wrong > 0 then
            println!("event=box status=wrong what=", what, " pixels=", wrong)
        else
            ()
in
    wrong
end

#endif
