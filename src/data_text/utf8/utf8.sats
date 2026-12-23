staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_scalar.sats"

(* Offsets always refer to the original UTF-8 source, never to a normalized
   or visually reordered copy. Invalid sequences retain their source span. *)
(* Nullary outcome tags and a flat record avoid allocating a payload object
   for every scalar under ATS_MEMALLOC_LIBC. Only Utf8Scalar carries a value. *)
datatype Utf8Outcome =
    | Utf8End of ()
    | Utf8Scalar of ()
    | Utf8Malformed of ()

(* The step at an offset o: next never lies before it (it is o itself at the end). *)
typedef Utf8Step(o:int) = [k:int | o <= k] @{
    kind = Utf8Outcome,
    value = UnicodeScalar,
    next = int(k)
}

(* A window byte: a byte of the source (0..255), or ~1 for a byte past the logical length of a
   Buf (buf_peek), which no UTF-8 rule accepts. *)
typedef Utf8Byte = [v:int | ~1 <= v; v < 256] int(v)

(* A decoded value: a scalar, the well-formed sequences of Unicode name no other number. *)
typedef Utf8Value = UnicodeScalar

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

(* Length is a span of the logical length of at most UTF8_DECODE_MAX_BYTES (a
   length cap, not recursion fuel). Decoding measures first, then allocates
   exactly one entry of each column per emitted scalar. *)
macdef UTF8_DECODE_MAX_BYTES = 268435456

stadef UTF8_DECODE_LIMIT = 268435456

(* The most scalars a text holds: each of its columns takes 4 bytes per scalar and is at most
   SZ_MAX bytes long. *)
macdef SCALAR_TEXT_MAX_COUNT = 268435455

stadef SCALAR_TEXT_LIMIT = 268435455

(* A byte offset of the decoded source, its end included. *)
typedef SourceOffset = [o:nat | o <= UTF8_DECODE_LIMIT] int(o)

(* n scalars in three typed columns (value, source start, source end) of c entries each, n <= c (a
   composed text keeps the columns it was composed in): what is stored is a scalar or an offset by
   its type, so a read needs no check. errors counts the malformed subparts met while decoding.
   ScalarText hides n for code that only passes it around. *)
datavtype ScalarTextOf(n:int) =
    | {c:nat | 0 <= n; n <= c; c <= SCALAR_TEXT_LIMIT}{lv,ls,le:addr} ScalarText of (
          arrayptr(UnicodeScalar, lv, c),
          arrayptr(SourceOffset, ls, c),
          arrayptr(SourceOffset, le, c),
          int(c),
          int(n),
          [e:nat] int(e)
      )

vtypedef ScalarText = [n:nat] ScalarTextOf(n)

(* A text of count scalars, each U+0000 at offset 0, to be written with scalar_put_at. *)
fun scalar_text_make{n:nat | n <= SCALAR_TEXT_LIMIT}(
    count: int(n),
    errors: [e:nat] int(e)
):<1> ScalarTextOf(n)
(* The first count scalars of the text, in the same columns. *)
fun scalar_text_first{n,m:nat | m <= n}(text: ScalarTextOf(n), count: int(m)):<> ScalarTextOf(m)
(* The entries each column of the text has room for. *)
fun scalar_text_room{n:nat}(
    text: !ScalarTextOf(n)
):<> [c:nat | n <= c; c <= SCALAR_TEXT_LIMIT] int(c)

datavtype DecodeResult =
    | DecodedText of ScalarText
    | InvalidTextSpan of ()

(* The step at offset when 0 <= offset < limit <= the logical length of the source; any other
   offset or limit is the end (Utf8End, next = offset). *)
fun utf8_step{l,o:int}(source: !Buf, limit: int(l), offset: int(o)):<1> Utf8Step(o)
(* The step at an offset below the limit; the limit is within the logical length of the source
   (a byte past the length reads as an invalid byte and ends the subpart as malformed). *)
fun utf8_advance{l,o:nat | o < l}(source: !Buf, limit: int(l), offset: int(o)):<1> Utf8Advance(o, l)

(* The length is a natural: it is compared here (the module's one length gate) against the logical
   length and UTF8_DECODE_MAX_BYTES; any longer span, and one of more than SCALAR_TEXT_MAX_COUNT
   scalars, is InvalidTextSpan. *)
fun text_decode{l:nat}(source: !Buf, length: int(l)):<1> DecodeResult
fun scalar_count{n:nat}(text: !ScalarTextOf(n)):<> [n <= SCALAR_TEXT_LIMIT] int(n)
(* The malformed subparts counted while decoding (kept through composition, which can leave fewer scalars). *)
fun scalar_errors{n:nat}(text: !ScalarTextOf(n)):<> [e:nat] int(e)
fun scalar_value_at{n,i:nat | i < n}(text: !ScalarTextOf(n), index: int(i)):<> UnicodeScalar
fun scalar_start_at{n,i:nat | i < n}(text: !ScalarTextOf(n), index: int(i)):<> SourceOffset
fun scalar_end_at{n,i:nat | i < n}(text: !ScalarTextOf(n), index: int(i)):<> SourceOffset
(* Overwrite scalar i (value, source start, source end). *)
fun scalar_put_at{n,i:nat | i < n}(
    text: !ScalarTextOf(n),
    index: int(i),
    value: UnicodeScalar,
    start: SourceOffset,
    finish: SourceOffset
):<!wrt> void

(* Scalar i of the text becomes scalar j of the parent, its source offsets counted from origin. The
   offsets of a parent's scalars never precede the origin of a window that starts at a scalar
   boundary, but no type says so: one that does is refused and nothing is stored. *)
datatype WindowScalar =
    | WindowScalarStored
    | WindowScalarBeforeOrigin

fun scalar_put_window{p,j:nat | j < p}{n,i:nat | i < n}(
    text: !ScalarTextOf(n),
    index: int(i),
    parent: !ScalarTextOf(p),
    source: int(j),
    origin: SourceOffset
):<!wrt> WindowScalar
(* The value of scalar index of the text, ~1 when the index names none (a position a caller cannot
   relate to this text). *)
fun scalar_value_read{n:nat}{i:int}(text: !ScalarTextOf(n), index: int(i)):<> UnicodeScalarRead
fun scalar_dispose(text: ScalarText):<1> void
