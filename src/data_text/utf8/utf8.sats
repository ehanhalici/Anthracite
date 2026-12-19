staload "mem.sats"
staload "foundation/arith.sats"

(* Offsets always refer to the original UTF-8 source, never to a normalized
   or visually reordered copy. Invalid sequences retain their source span. *)
(* Nullary outcome tags and a flat record avoid allocating a payload object
   for every scalar under ATS_MEMALLOC_LIBC. Only Utf8Scalar carries a value. *)
datatype Utf8Outcome =
    | Utf8End of ()
    | Utf8Scalar of ()
    | Utf8Malformed of ()

typedef Utf8Step = @{
    kind = Utf8Outcome,
    value = int,
    next = int
}

(* A window byte: a byte of the source (0..255), or ~1 for a byte past the logical length of a
   Buf (buf_peek), which no UTF-8 rule accepts. *)
typedef Utf8Byte = [v:int | ~1 <= v; v < 256] int(v)

(* A decoded value is below 2^21 (at most 21 payload bits of a four-byte sequence). *)
stadef UTF8_VALUE_LIMIT = 2097152
typedef Utf8Value = [v:nat | v < UTF8_VALUE_LIMIT] int(v)

(* A borrowed source reader supplies at most four bytes, without buffer allocation. The readable
   byte count a is a static index; the bytes at and past a are never decoded. Buf and Doc share
   maximal-subpart decoding through this kernel. *)
typedef Utf8WindowOf(a:int) = @{
    available = int(a),
    first = Utf8Byte,
    second = Utf8Byte,
    third = Utf8Byte,
    fourth = Utf8Byte
}

(* A step always advances: next lies strictly after the offset, so no caller needs a fuel
   counter or an abort for a stalled decode. whole is true for a scalar, false for a malformed
   subpart (value 0). *)
typedef Utf8Advance(o:int,m:int) = [k:int | o < k; k <= m] @{
    whole = bool,
    value = Utf8Value,
    next = int(k)
}

(* The readable byte count of the window at an offset below the limit: min(4, limit - offset). *)
fun utf8_window_size{l,o:nat | o < l}(
    limit: int(l),
    offset: int(o)
):<> [a:int | 1 <= a; a <= 4; o + a <= l] int(a)

(* The step of the window read at offset, the window lying below the limit (o + a <= l). *)
fun utf8_window_advance{a:int | 1 <= a; a <= 4}{l,o:nat | o + a <= l}(
    window: Utf8WindowOf(a),
    limit: int(l),
    offset: int(o)
):<> Utf8Advance(o, o + a)

(* The backward counterpart of the window: the readable byte count a before an offset (at most
   four, never more than the offset), the byte just before the offset first. The bytes past a are
   never read. A Buf and a Doc fill it from their own bytes and share one retreat. *)
typedef Utf8TailOf(a:int) = @{
    available = int(a),
    one = Utf8Byte,
    two = Utf8Byte,
    three = Utf8Byte,
    four = Utf8Byte
}

(* The readable byte count of the tail before an offset above zero: min(4, offset). *)
fun utf8_tail_size{o:pos}(offset: int(o)):<> [a:int | 1 <= a; a <= 4; a <= o] int(a)

(* The start of the scalar (or malformed subpart) that ends at the offset, in a text that ends
   there: the lead byte within the tail whose forward step ends exactly at the offset, else the
   byte just before it (a stray continuation byte is one byte, as in the forward step). It always
   moves back. *)
fun utf8_retreat{a:int | 1 <= a; a <= 4}{o:int | a <= o}(
    tail: Utf8TailOf(a),
    offset: int(o)
):<> [r:nat | r < o] int(r)

(* The retreat over the bytes of a Buf: the start of the character that ends at the offset;
   offset 0 stays 0. *)
fn utf8_back{o:nat}(source: !Buf, offset: int(o)):<1> [r:nat | r <= o; r == 0 || r < o] int(r)

(* n scalars in three word columns (value, source start, source end): the capacity
   of every column holds 4*n bytes, so scalar i < n is a proven offset, and 4*n is a size
   (4 * n <= SZ_MAX), so a count derived from n needs no overflow test. scalar_text_of
   establishes that once; ScalarText hides n for code that only passes it around. *)
datavtype ScalarTextOf(n:int) =
    | {a,b,c:nat | 0 <= n; 4 * n <= a; 4 * n <= b; 4 * n <= c; 4 * n <= SZ_MAX} ScalarText of (
          BufN(a),
          BufN(b),
          BufN(c),
          int(n),
          [e:nat] int(e)
      )

vtypedef ScalarText = [n:nat] ScalarTextOf(n)

(* The text of the columns: a column capacity is a size (mem.sats), so 4 * n <= SZ_MAX follows from
   4 * n <= a; read once here, no test. *)
fun scalar_text_of{n,a,b,c:nat | 4 * n <= a; 4 * n <= b; 4 * n <= c}(
    values: BufN(a),
    starts: BufN(b),
    ends: BufN(c),
    count: int(n),
    errors: [e:nat] int(e)
):<> ScalarTextOf(n)

datavtype DecodeResult =
    | DecodedText of ScalarText
    | InvalidTextSpan of ()

(* The step at offset when 0 <= offset < limit <= the logical length of the source; any other
   offset or limit is the end (Utf8End, next = offset). *)
fun utf8_step{l,o:int}(source: !Buf, limit: int(l), offset: int(o)):<1> Utf8Step
(* The step at an offset below the limit; the limit is within the logical length of the source
   (a byte past the length reads as an invalid byte and ends the subpart as malformed). *)
fun utf8_advance{l,o:nat | o < l}(source: !Buf, limit: int(l), offset: int(o)):<1> Utf8Advance(o, l)

(* Length is a span of the logical length of at most UTF8_DECODE_MAX_BYTES (a
   length cap, not recursion fuel: 4 * count of the three columns stays below
   2^31, the signed int range). Decoding measures first, then allocates
   exactly three words per emitted scalar. *)
macdef UTF8_DECODE_MAX_BYTES = 268435456

stadef UTF8_DECODE_LIMIT = 268435456

(* The length comes from outside the module as a plain int: it is read once here (the module's
   one length gate) against 0, the logical length and UTF8_DECODE_MAX_BYTES; any other length is
   InvalidTextSpan. *)
fun text_decode(source: !Buf, length: int):<1> DecodeResult
fun scalar_count{n:nat}(text: !ScalarTextOf(n)):<> [4 * n <= SZ_MAX] int(n)
(* The malformed subparts counted while decoding (kept through composition, which can leave fewer scalars). *)
fun scalar_errors{n:nat}(text: !ScalarTextOf(n)):<> [e:nat] int(e)
(* The three columns are stored words read back through one checked reader (the columns are word
   buffers shared with normalization and the analysis window, so a stored word carries no range
   in its type): a negative word is logged (event=int_range status=rejected) and read as 0, so
   the value / source offsets are naturals. *)
fun scalar_value_at{n,i:nat | i < n}(text: !ScalarTextOf(n), index: int(i)):<1> [v:nat] int(v)
fun scalar_start_at{n,i:nat | i < n}(text: !ScalarTextOf(n), index: int(i)):<1> [o:nat] int(o)
fun scalar_end_at{n,i:nat | i < n}(text: !ScalarTextOf(n), index: int(i)):<1> [o:nat] int(o)
(* Overwrite scalar i (value, source start, source end). *)
fun scalar_put_at{n,i:nat | i < n}(
    text: !ScalarTextOf(n),
    index: int(i),
    value: int,
    start: int,
    finish: int
):<!wrt> void

(* A column read at an index that comes from outside the text: the value / source start / source
   end of scalar index when 0 <= index < count, ~1 when the index names no scalar (the typed
   sentinel replaces a found flag; a stored word is never negative, see the readers above). *)
typedef ScalarRead = [v:int | ~1 <= v] int(v)

fun scalar_value_read{n:nat}(text: !ScalarTextOf(n), index: int):<1> ScalarRead
fun scalar_start_read{n:nat}(text: !ScalarTextOf(n), index: int):<1> ScalarRead
fun scalar_end_read{n:nat}(text: !ScalarTextOf(n), index: int):<1> ScalarRead
(* True iff index names a scalar of the text and that scalar's value / source start / source end is want. *)
fun scalar_value_is{n:nat}(text: !ScalarTextOf(n), index: int, want: int):<1> bool
fun scalar_start_is{n:nat}(text: !ScalarTextOf(n), index: int, want: int):<1> bool
fun scalar_end_is{n:nat}(text: !ScalarTextOf(n), index: int, want: int):<1> bool
fun scalar_dispose(text: ScalarText):<1> void
