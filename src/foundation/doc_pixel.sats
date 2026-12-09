(* Document coordinates. A y position in a document (a line's or a node's y, a caret's or an anchor
   target's y), a scroll offset into a document and a document or content height (rows times a line
   height, the sum of row heights) are not Px: rows times a line height can exceed 2^24, and a long
   document exceeds 2^31. They are a separate range class held in a 64-bit llint.

   The bound is the product of two bounds the document already has, no new limit: a document has
   fewer than DOC_PX_LINES = 2^28 lines (DOC_LINE_MAX = 2^28 - 1, data_ast/document/doc.sats) and
   the step of one line (its height in the layout) is an int, below DOC_PX_LINE = 2^31; a document
   y or height is a sum of line steps, so it is at most DOC_PX_MAX = DOC_PX_LINES * DOC_PX_LINE =
   2^59. A layout walk states that bound as y <= DOC_PX_LINE * (the lines laid out so far). The rows
   of a document (at most DOC_PX_ROWS = 2^30) times a document line height (at most DOC_PX_ROW =
   PX_SUM_MAX = 2^27, font_document_line_px is a PxSumNat) stay below it too (docpx_rows). A sum or
   difference of up to 16 such values fits a signed 64-bit llint: the arithmetic on them is proven
   by the bound alone and lowers to the unchecked 64-bit instructions bound in src/airlock.sats
   (llint_add, llint_sub, llint_mul, llint_ndiv, llint_nmod). Those rest on "a C long long is 64
   bits" (tools/lint/tcb.toml, c_long_long_is_64_bits).

   A screen coordinate widens to a document coordinate for free (llint_of_int, the identity on the
   value). Operators: foundation/doc_pixel_ops.hats. *)

staload "foundation/pixel.sats"

stadef I64_MIN = ~9223372036854775808
stadef I64_MAX = 9223372036854775807

stadef DOC_PX_LINES = 268435456
stadef DOC_PX_LINE = 2147483648
stadef DOC_PX_MAX = 576460752303423488
stadef DOC_PX_ROWS = 1073741824
stadef DOC_PX_ROW = PX_SUM_MAX

(* A document y, height or scroll offset. *)
typedef DocPx = [v:nat | v <= DOC_PX_MAX] llint(v)
(* A difference of two of them (a y relative to the scroll offset, a scroll step). *)
typedef DocPxD = [v:int | ~DOC_PX_MAX <= v; v <= DOC_PX_MAX] llint(v)

(* The no-overflow conditions of the 64-bit operations, as arith.sats states them for int. *)
stadef ADD64_FITS(a:int,b:int) = I64_MIN <= a + b && a + b <= I64_MAX
stadef SUB64_FITS(a:int,b:int) = I64_MIN <= a - b && a - b <= I64_MAX
stadef MUL64_FITS(a:int,b:int) = I64_MIN <= a * b && a * b <= I64_MAX

(* The widening of an int: the same value as an llint (the prelude's g1int2int_int_llint). *)
fun{} llint_of_int{v:int}(v: int(v)):<> llint(v)

(* rows * line height for a row count of at most DOC_PX_ROWS and a line height of at most
   DOC_PX_ROW: at most DOC_PX_ROWS * DOC_PX_ROW = 2^57 by the product lemma of arith.sats. *)
fun{} docpx_rows{r,h:nat | r <= DOC_PX_ROWS; h <= DOC_PX_ROW}(
    rows: int(r),
    lh: int(h)
):<> [c:nat | c <= DOC_PX_ROWS * DOC_PX_ROW] llint(c)
