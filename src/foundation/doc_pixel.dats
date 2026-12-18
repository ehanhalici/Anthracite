(* The template bodies of the document coordinate faces (foundation/doc_pixel.sats). Bodies call
   the unchecked 64-bit bindings of airlock.sats by name. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"

implement{} llint_of_int{v}(v) = g1int2int_int_llint(v)

implement{} pen_of{v}(x) =
    (* 16 * PX_MAX = 2^28 *)
    if x > 268435456 then
        268435456
    else if x < arith_neg(268435456) then
        arith_neg(268435456)
    else
        x

(* clamp: a distance past 2^30 pixels either way is outside every window *)
fn{} window_cut{v:int | I64_MIN + 1073741824 <= v; v <= I64_MAX - 1073741824}(
    v: llint(v)
):<> WindowY =
    if v > 1073741824LL then
        1073741824
    else if llint_add(v, 1073741824LL) < 0LL then
        arith_sub(0, 1073741824)
    else
        int_of_llint(v)

implement{} docpx_offset{a,b}(y, from) = window_cut(llint_sub(y, from))

implement{} docpx_window{t,a,b}(top, y, scroll) =
    window_cut(llint_add(llint_of_int(top), llint_sub(y, scroll)))

(* clamp: a height past 2^30 pixels reaches below every window *)
implement{} docpx_height{h}(h) =
    if h < 1073741824LL then
        int_of_llint(h)
    else
        1073741824

implement{} docpx_rows{r,h}(rows, lh) = let
    prval pf = mul_make{r,h}()
    prval () = arith_mul_nat_bound{DOC_PX_ROWS,DOC_PX_ROW}(pf)
in
    llint_mul(llint_of_int(rows), llint_of_int(lh))
end

(* whole = q * unit + rest. q * part <= q * unit, as part <= unit; and rest * part / unit <= rest,
   as a quotient above rest would need a dividend of at least (rest + 1) * unit. *)
implement{} docpx_scaled{m,t,d}(whole, part, unit) = let
    prval [q:int,r:int] pdm = divmod_istot{m,d}()
    prval () = divmod_mul_elim(pdm)
    prval pqd = divmod_elim(pdm)
    prval pqt = mul_make{q,t}()
    prval pqs = mul_make{q,d - t}()
    prval () = mul_nat_nat_nat(pqt)
    prval () = mul_nat_nat_nat(pqs)
    prval () = mul_isfun(mul_distribute(pqt, pqs), pqd)
    prval () = mul_elim(pqd)
    val high = llint_ndiv(whole, unit)
    val rest = llint_sub(whole, llint_mul{q,d}(high, unit))
    prval prt = mul_make{r,t}()
    prval () = arith_mul_nat_bound{SCALE_PART_MAX,SCALE_PART_MAX}(prt)
    prval prs = mul_make{r,d - t}()
    prval () = mul_nat_nat_nat(prs)
    prval prd = mul_distribute(prt, prs)
    prval [k:int,e:int] pdk = divmod_istot{r * t,d}()
    prval () = divmod_mul_elim(pdk)
    prval pkd = divmod_elim(pdk)
    prval () = (
        sif k > r then let
            prval pover = mul_make{k - r - 1,d}()
            prval () = mul_nat_nat_nat(pover)
            prval pone = mul_make{1,d}()
            prval () = mul_isfun(mul_distribute2(mul_distribute2(prd, pone), pover), pkd)
        in
        end else
            ()
    ): [k <= r] void
in
    llint_add(llint_mul{q,t}(high, part), llint_ndiv{r * t,d}(llint_mul{r,t}(rest, part), unit))
end

(* v = q * 2^30 + r with 0 <= r < 2^30 (the prelude DIVMOD lemmas): q <= 2^30 since v <= 2^60. *)
implement{} docpx_split{v}(v) = let
    prval [q:int,r:int] pdm = divmod_istot{v,DOC_PX_WORD}()
    prval () = divmod_mul_elim(pdm)
    val word = llint_of_int(DOC_PX_WORD_VALUE)
    val high = llint_ndiv(v, word)
    val low = llint_sub(v, llint_mul(high, word))
in
    @(int_of_llint(high), int_of_llint(low))
end

implement{} docpx_join(hi, lo) =
    llint_add(llint_mul(llint_of_int(hi), llint_of_int(DOC_PX_WORD_VALUE)), llint_of_int(lo))
