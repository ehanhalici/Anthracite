staload "mem.sats"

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

(* A borrowed source reader supplies at most four bytes, without buffer
   allocation. Buf and Doc share maximal-subpart decoding through this kernel. *)
typedef Utf8Window = @{
    available = int,
    first = int,
    second = int,
    third = int,
    fourth = int
}

fun utf8_window_step(window: Utf8Window, offset: int): Utf8Step

(* The same window with its readable byte count a as a static index, and a
   step that always advances: next lies strictly after the offset, so no
   caller needs a fuel counter or an abort for a stalled decode. whole is
   true for a scalar, false for a malformed subpart. *)
typedef Utf8WindowOf(a:int) = @{
    available = int(a),
    first = int,
    second = int,
    third = int,
    fourth = int
}

typedef Utf8Advance(o:int,m:int) = [k:int | o < k; k <= m] @{
    whole = bool,
    value = int,
    next = int(k)
}

fun utf8_window_advance{a:int | 1 <= a; a <= 4}{o:nat}(
    window: Utf8WindowOf(a),
    offset: int(o)
): Utf8Advance(o, o + a)

(* n scalars in three word columns (value, source start, source end): the capacity
   of every column holds 4*n bytes, so scalar i < n is a proven offset. The
   constructors establish that once; ScalarText hides n for code that only passes it around. *)
datavtype ScalarTextOf(n:int) =
    | {a,b,c:nat | 0 <= n; 4 * n <= a; 4 * n <= b; 4 * n <= c} ScalarText of (
          BufN(a),
          BufN(b),
          BufN(c),
          int(n),
          [e:nat] int(e)
      )

vtypedef ScalarText = [n:nat] ScalarTextOf(n)

datavtype DecodeResult =
    | DecodedText of ScalarText
    | InvalidTextSpan of ()

fun utf8_step(source: !Buf, limit: int, offset: int): Utf8Step
(* The step at an offset below the limit; the limit is within the logical length of the source
   (a byte past the length reads as an invalid byte and ends the subpart as malformed). *)
fun utf8_advance{l,o:nat | o < l}(source: !Buf, limit: int(l), offset: int(o)): Utf8Advance(o, l)

(* Length is a span of the logical length of at most UTF8_DECODE_MAX_BYTES (a
   length cap, not recursion fuel: 4 * count of the three columns stays below
   2^31, the signed int range). Decoding measures first, then allocates
   exactly three words per emitted scalar. *)
macdef UTF8_DECODE_MAX_BYTES = 268435456

fun text_decode(source: !Buf, length: int): DecodeResult
fun scalar_count{n:nat}(text: !ScalarTextOf(n)): int(n)
(* The malformed subparts counted while decoding (kept through composition, which can leave fewer scalars). *)
fun scalar_errors{n:nat}(text: !ScalarTextOf(n)): [e:nat] int(e)
(* The three columns are stored words read back through a checked reader: a negative word is logged
   (event=int_range status=rejected) and read as 0, so the value / source offsets are naturals. *)
fun scalar_value_at{n,i:nat | i < n}(text: !ScalarTextOf(n), index: int(i)): [v:nat] int(v)
fun scalar_start_at{n,i:nat | i < n}(text: !ScalarTextOf(n), index: int(i)): [o:nat] int(o)
fun scalar_end_at{n,i:nat | i < n}(text: !ScalarTextOf(n), index: int(i)): [o:nat] int(o)
(* Overwrite scalar i (value, source start, source end). *)
fun scalar_put_at{n,i:nat | i < n}(
    text: !ScalarTextOf(n),
    index: int(i),
    value: int,
    start: int,
    finish: int
): void
(* An index that comes from outside the text: @(true, x) when 0 <= index < count, @(false, 0)
   otherwise. The caller must test the flag. *)
fun scalar_value_opt{n:nat}(text: !ScalarTextOf(n), index: int): @(bool, int)
fun scalar_start_opt{n:nat}(text: !ScalarTextOf(n), index: int): @(bool, int)
fun scalar_end_opt{n:nat}(text: !ScalarTextOf(n), index: int): @(bool, int)
(* True iff index names a scalar of the text and that scalar's value / source start / source end is want. *)
fun scalar_value_is{n:nat}(text: !ScalarTextOf(n), index: int, want: int): bool
fun scalar_start_is{n:nat}(text: !ScalarTextOf(n), index: int, want: int): bool
fun scalar_end_is{n:nat}(text: !ScalarTextOf(n), index: int, want: int): bool
fun scalar_dispose(text: ScalarText): void
