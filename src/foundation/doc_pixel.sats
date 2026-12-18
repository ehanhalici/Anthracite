(* Document coordinates. A y position in a document (a line's or a node's y, a caret's or an anchor
   target's y), a scroll offset into a document and a document or content height (rows times a line
   height, the sum of row heights) are not Px: rows times a line height can exceed 2^24, and a long
   document exceeds 2^31. They are a separate range class held in a 64-bit llint.

   The bound follows from bounds the document already has, no new limit. A line's step (its height
   in the layout) is at most DOC_PX_ROW_STEP * (its rows) + DOC_PX_LINE_STEP: a row of it, and each
   block (image, embed, math) placed on it, is at most DOC_PX_ROW_STEP = 2^29 tall (4 * PX_SUM_MAX
   covers a scaled row height and a block of at most PX_SUM_MAX with its pads), its own extras are
   at most DOC_PX_LINE_STEP = 2^30, and its rows (and its blocks) are at most its bytes + 1. A
   layout walk that has consumed b bytes of the text and laid out l lines so has
   y <= DOC_PX_ROW_STEP * b + (DOC_PX_ROW_STEP + DOC_PX_LINE_STEP) * l, with b <= DOC_TEXT_MAX
   < 2^30 and l < 2^28 (DOC_LINE_MAX = 2^28 - 1, data_ast/document/doc.sats): every document y or
   height is below 2^59 + 2^58 + 2^57 < DOC_PX_MAX = 2^60. The rows of a document (at most
   DOC_PX_ROWS = 2^30) times a document line height (at most DOC_PX_ROW = PX_SUM_MAX = 2^27,
   font_document_line_px is a PxSumNat) stay below it too (docpx_rows). A sum or difference of up
   to 7 such values fits a signed 64-bit llint: the arithmetic on them is proven by the bound alone
   and lowers to the unchecked 64-bit instructions bound in src/airlock.sats (llint_add, llint_sub,
   llint_mul, llint_ndiv, llint_nmod). Those rest on "a C long long is 64 bits"
   (tools/lint/tcb.toml, c_long_long_is_64_bits).

   A screen coordinate widens to a document coordinate for free (llint_of_int, the identity on the
   value). Operators: foundation/doc_pixel_ops.hats. *)

staload "foundation/pixel.sats"

stadef I64_MIN = ~9223372036854775808
stadef I64_MAX = 9223372036854775807

stadef DOC_PX_ROW_STEP = 536870912
stadef DOC_PX_LINE_STEP = 1073741824
stadef DOC_PX_MAX = 1152921504606846976
stadef DOC_PX_ROWS = 1073741824
stadef DOC_PX_ROW = PX_SUM_MAX

(* A document y, height or scroll offset. *)
typedef DocPx = [v:nat | v <= DOC_PX_MAX] llint(v)
(* A difference of two of them (a y relative to the scroll offset, a scroll step). *)
typedef DocPxD = [v:int | ~DOC_PX_MAX <= v; v <= DOC_PX_MAX] llint(v)

(* The y of a row or a block inside a document: its line's y and an offset inside that line, each a
   document coordinate. *)
typedef DocY = [v:nat | v <= DOC_PX_MAX + DOC_PX_MAX] llint(v)
(* A scroll offset a view is drawn at: any document y, or a step above the top. *)
typedef DocYD = [v:int | ~(DOC_PX_MAX + DOC_PX_MAX) <= v; v <= DOC_PX_MAX + DOC_PX_MAX] llint(v)
(* The top of a view in its document: a line's y and a scroll offset from it. *)
stadef DOC_VIEW_MAX = DOC_PX_MAX + DOC_PX_MAX + DOC_PX_MAX
typedef DocViewY = [v:int | ~DOC_VIEW_MAX <= v; v <= DOC_VIEW_MAX] llint(v)
(* Where a document y is against another one (a scroll offset), as a window distance. *)
stadef WINDOW_Y_MAX = 1073741824
typedef WindowY = [v:int | ~WINDOW_Y_MAX <= v; v <= WINDOW_Y_MAX] int(v)
(* The height of a view: such a distance, not negative. *)
typedef WindowH = [v:nat | v <= WINDOW_Y_MAX] int(v)

(* The no-overflow conditions of the 64-bit operations, as arith.sats states them for int. *)
stadef ADD64_FITS(a:int,b:int) = I64_MIN <= a + b && a + b <= I64_MAX
stadef SUB64_FITS(a:int,b:int) = I64_MIN <= a - b && a - b <= I64_MAX
stadef MUL64_FITS(a:int,b:int) = I64_MIN <= a * b && a * b <= I64_MAX

(* The widening of an int: the same value as an llint (the prelude's g1int2int_int_llint). *)
(* A pen place (foundation/pixel.sats): x itself within 16 * PX_MAX, else the bound on its side. *)
fun{} pen_of{v:int}(x: int(v)):<> PenPos

fun{} llint_of_int{v:int}(v: int(v)):<> llint(v)

(* y - from as a window distance: exact within WINDOW_Y_MAX, else that far off, which no window
   reaches. *)
fun{} docpx_offset
    {a,b:int | ~DOC_VIEW_MAX <= a; a <= DOC_VIEW_MAX; ~DOC_VIEW_MAX <= b; b <= DOC_VIEW_MAX}
(y: llint(a), from: llint(b)):<> WindowY

(* Where a document y is in the window: the document's top, scrolled up by scroll, is at top. Exact
   within WINDOW_Y_MAX, else that far off, which no window reaches. *)
fun{} docpx_window
    {t,a,b:int |
        ~WINDOW_Y_MAX <= t;
        t <= WINDOW_Y_MAX;
        ~DOC_VIEW_MAX <= a;
        a <= DOC_VIEW_MAX;
        ~DOC_VIEW_MAX <= b;
        b <= DOC_VIEW_MAX
    }
(top: int(t), y: llint(a), scroll: llint(b)):<> WindowY

(* A height of the document as the height of a view: exact within WINDOW_Y_MAX, else cut there. *)
fun{} docpx_height{h:nat | h <= DOC_PX_MAX + DOC_PX_MAX}(h: llint(h)):<> WindowH

(* rows * line height for a row count of at most DOC_PX_ROWS and a line height of at most
   DOC_PX_ROW: at most DOC_PX_ROWS * DOC_PX_ROW = 2^57 by the product lemma of arith.sats. *)
fun{} docpx_rows{r,h:nat | r <= DOC_PX_ROWS; h <= DOC_PX_ROW}(
    rows: int(r),
    lh: int(h)
):<> [c:nat | c <= DOC_PX_ROWS * DOC_PX_ROW] llint(c)

(* whole * part / unit rounded down: whole shrunk as part is to unit (a scroll bar's thumb in its
   track, a thumb's place in the document). The product itself may not fit 64 bits, so it is taken
   of the quotient and of the rest of whole / unit: the same value, with no step above whole but
   rest * part, at most 2^62. *)
stadef SCALE_PART_MAX = 2147483648

fun{} docpx_scaled
    {m,t:nat;
        d:pos |
        m <= DOC_PX_MAX + DOC_PX_MAX;
        t <= d;
        t <= SCALE_PART_MAX;
        m <= SCALE_PART_MAX || d <= SCALE_PART_MAX
    }
(whole: llint(m), part: llint(t), unit: llint(d)):<> [v:nat | v <= m] llint(v)

(* The two 32-bit words a document coordinate is stored in (a Buf holds 32-bit words): the high
   word is v / 2^30 (at most 2^30, since v <= 2^60), the low word v mod 2^30. Each word is a
   natural int; the high word is 2^30 only with a low word of 0 (v = DOC_PX_MAX), and joining two
   such words gives the same value back. *)
stadef DOC_PX_WORD = 1073741824

(* The same bound as a value, for the read of a stored word. *)
macdef DOC_PX_WORD_VALUE = 1073741824

stadef DOC_PX_WORDS(h:int,l:int) =
    0 <= h && 0 <= l && l < DOC_PX_WORD && h * DOC_PX_WORD + l <= DOC_PX_MAX

fun{} docpx_split{v:nat | v <= DOC_PX_MAX}(
    v: llint(v)
):<> [h,l:int | DOC_PX_WORDS(h,l); h * DOC_PX_WORD + l == v] @(int(h), int(l))
fun{} docpx_join{h,l:int | DOC_PX_WORDS(h,l)}(hi: int(h), lo: int(l)):<> llint(h * DOC_PX_WORD + l)
