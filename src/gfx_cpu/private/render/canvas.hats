(* The storage of the frame. *)

(* n pixels, all black. *)
fn pixels_make{n:pos | n <= PIXELS_MAX}(
    n: int(n)
):<1> [l:addr] (array_v(Pixel, l, n), mfree_gc_v(l) | ptr(l)) = let
    val (pixels, gc | p) = mem_array_ptr_alloc<Pixel>(i2sz(n))
    val () = array_initize_elt<Pixel>(!p, i2sz(n), PIXEL_SEAL)
in
    (pixels, gc | p)
end

fn canvas_free{w,h:int}(canvas: Canvas(w, h, null, 0, 0, true)):<1> void = let
    val+ ~CANVAS(_, here, gc | p, c, _, _) = canvas
    prval PixelsHere(pixels) = here
in
    mem_array_ptr_free<Pixel>(pixels, gc | p, i2sz(c))
end

(* The quotient of a natural by a divisor no larger is at least 1. *)
prfn quotient_pos{x:nat}{y:pos | y <= x}(): [ndiv(x,y) >= 1] void = let
    prval [q:int,r:int] pdm = divmod_istot{x,y}()
    prval () = divmod_mul_elim(pdm)
    prval pq = divmod_elim(pdm)
in
    sif q <= 0 then let
        prval pe = mul_make{~q,y}()
        prval () = mul_nat_nat_nat(pe)
        prval () = mul_isfun(mul_negate(pe), pq)
    in
    end else
        ()
end

(* The rows of a frame of w pixels a row, at most h of them, and its pixels. *)
typedef RowsHeld(w:int,h:int) = [r,n:pos | r <= h; n <= PIXELS_MAX] (MUL(r, w, n) | int(r), int(n))

(* As many of the h rows of w pixels as a frame may hold: all of them but for a window no memory holds
   the pixels of. *)
fn rows_that_fit{w,h:pos | w <= PX_MAX; h <= PX_MAX}(w: int(w), h: int(h)):<> RowsHeld(w, h) = let
    prval pq = mul_make{ndiv(PIXELS_MAX,w),w}()
    prval () = quotient_mul_le{PIXELS_MAX}{w}()
    prval () = quotient_pos{PIXELS_MAX}{w}()
    val most = arith_ndiv(PIXELS_MAX_VALUE, w)
in
    if h <= most then let
        prval pf = mul_make{h,w}()
        prval beside = mul_make{ndiv(PIXELS_MAX,w) - h,w}()
        prval () = mul_nat_nat_nat(beside)
        prval () = mul_isfun(mul_distribute2(pf, beside), pq)
        prval () = mul_pos_pos_pos(pf)
        prval () = mul_elim(pf)
    in
        (pf | h, arith_mul(h, w))
    end else let
        prval () = mul_pos_pos_pos(pq)
        prval () = mul_elim(pq)
    in
        (pq | most, arith_mul(most, w))
    end
end
