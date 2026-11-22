staload "mem.sats"

(* Offsets always refer to the original UTF-8 source, never to a normalized
   or visually reordered copy. Invalid sequences retain their source span. *)
(* Nullary outcome tags and a flat record avoid allocating a payload object
   for every scalar under ATS_MEMALLOC_LIBC. Only Utf8Scalar carries a value. *)
datatype Utf8Outcome =
  | Utf8End of ()
  | Utf8Scalar of ()
  | Utf8Malformed of ()
typedef Utf8Step = @{kind=Utf8Outcome,value=int,next=int}
(* A borrowed source reader supplies at most four bytes, without buffer
   allocation. Buf and Doc share maximal-subpart decoding through this kernel. *)
typedef Utf8Window = @{available=int,first=int,second=int,third=int,fourth=int}
fun utf8_window_step(window: Utf8Window,offset: int): Utf8Step
(* The same window with its readable byte count a as a static index, and a
   step that always advances: next lies strictly after the offset, so no
   caller needs a fuel counter or an abort for a stalled decode. whole is
   true for a scalar, false for a malformed subpart. *)
typedef Utf8WindowOf(a:int) = @{available=int(a),first=int,second=int,third=int,fourth=int}
typedef Utf8Advance(o:int,m:int) = [k:int | o < k; k <= m] @{whole=bool,value=int,next=int(k)}
fun utf8_window_advance{a:int | 1 <= a; a <= 4}{o:nat}(window: Utf8WindowOf(a),offset: int(o)): Utf8Advance(o,o+a)

datavtype ScalarText = ScalarText of (Buf, Buf, Buf, int, int)
datavtype DecodeResult =
  | DecodedText of ScalarText
  | InvalidTextSpan of ()

fun utf8_step(source: !Buf, limit: int, offset: int): Utf8Step
(* The step at an offset below the limit; the limit is within the readable
   capacity of the source (a read beyond it stops the process). *)
fun utf8_advance{l,o:nat | o < l}(source: !Buf, limit: int(l), offset: int(o)): Utf8Advance(o,l)
(* Length is a readable capacity span of at most UTF8_DECODE_MAX_BYTES (a
   length cap, not recursion fuel: 4 * count of the three columns stays below
   2^31, the signed int range). Decoding measures first, then allocates
   exactly three words per emitted scalar. *)
macdef UTF8_DECODE_MAX_BYTES = 268435456
fun text_decode(source: !Buf, length: int): DecodeResult
fun scalar_count(text: !ScalarText): int
fun scalar_errors(text: !ScalarText): int
fun scalar_value(text: !ScalarText, index: int): int
fun scalar_start(text: !ScalarText, index: int): int
fun scalar_end(text: !ScalarText, index: int): int
fun scalar_dispose(text: ScalarText): void
