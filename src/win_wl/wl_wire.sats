(* The bytes of the Wayland protocol. A message is a run of 32-bit words in the machine's byte order: the
   object it is of, its size in bytes (the high half) with its number (the low half), and its arguments. A
   text is the count of its bytes, the NUL among them, the bytes, and what is missing to a whole word; an
   array is the same without a NUL.

   A word is 32 bits and no number: what it stands for is asked of it by name, within a range. What comes in
   is written by another program: a message is measured once, by message_head, and what reads an argument
   proves that it lies inside that measure. Pure. *)
staload "airlock.sats"
staload "foundation/arith.sats"
staload "mem.sats"

(* Room for what came in: the size of a message is at most 65535. *)
stadef INPUT_BYTES = 65536
stadef INPUT_WORDS = 16384
(* Room for what goes out. *)
stadef OUTPUT_BYTES = 16384
stadef OUTPUT_WORDS = 4096

macdef INPUT_BYTES = 65536
macdef OUTPUT_BYTES = 16384
macdef OUTPUT_WORDS = 4096

vtypedef InputBytes = BufN(INPUT_BYTES)
vtypedef OutputBytes = BufN(OUTPUT_BYTES)

typedef Word = @{
    bits = [b:int | I32_MIN <= b; b <= I32_MAX] int(b)
}

(* The word of a number. *)
fun word_of{v:int | I32_MIN <= v; v <= I32_MAX}(v: int(v)):<> Word
fun word_same(a: Word, b: Word):<> bool
fun word_is{v:int}(w: Word, v: int(v)):<> bool
(* The number it stands for without a sign, held at I32_MAX. *)
fun word_count(w: Word):<> [n:nat | n <= I32_MAX] int(n)
(* The one it stands for with a sign, held within lo .. hi. *)
fun word_held{lo,hi:int | lo <= hi}(
    w: Word,
    lo: int(lo),
    hi: int(hi)
):<> [v:int | lo <= v; v <= hi] int(v)
(* Whether a bit is set, the one of the mask: a power of two below 2^16. *)
fun word_has{b:pos | b < 65536}(w: Word, mask: int(b)):<> bool

(* Half a word. *)
typedef Half = natLt(65536)

fun word_high(w: Word):<> Half
fun word_low(w: Word):<> Half

(* Word i of the bytes. *)
fun word_at{n:nat}{i:nat | 4 * i + 4 <= n}(b: !BufN(n), i: int(i)):<> Word

(* The first message of what is in the bytes from word s to byte e: words of it, or HEAD_PARTIAL while some of
   it is still to come, or HEAD_BROKEN when no message has that size. *)
stadef HEAD_PARTIAL = 0
stadef HEAD_BROKEN = ~1

macdef HEAD_PARTIAL = 0
macdef HEAD_BROKEN = arith_neg(1)

typedef HeadWords(s:int,e:int) =
    [z:int | z == HEAD_PARTIAL || z == HEAD_BROKEN || (z >= 2 && 4 * s + 4 * z <= e)] int(z)

fun message_head{s,e:nat | 4 * s <= e; e <= INPUT_BYTES}(
    input: !InputBytes,
    s: int(s),
    e: int(e)
):<> HeadWords(s, e)

(* The text or the array whose count is word i of the input, in a message that ends before word e: how many
   bytes it has, its first at byte 4 * i + 4, or ~1 when it reaches past the message. *)
fun text_bytes{i,e:nat | i < e; e <= INPUT_WORDS}(
    input: !InputBytes,
    i: int(i),
    e: int(e)
):<> [n:int | n == ~1 || (n >= 0 && 4 * i + 4 + n <= 4 * e)] int(n)
(* The word after it. *)
fun text_end{i,e:nat | i < e; e <= INPUT_WORDS}{n:nat | 4 * i + 4 + n <= 4 * e}(
    i: int(i),
    e: int(e),
    n: int(n)
):<> [r:nat | i < r; r <= e] int(r)
(* Whether the n bytes from byte b on are the text s and its NUL. *)
fun text_is{b,n:nat | b + n <= INPUT_BYTES}(
    input: !InputBytes,
    b: int(b),
    n: int(n),
    s: string
):<> bool

(* ---- What goes out ----
   The next free word m goes in, the one after what was written comes out: that a message fits is in the
   types. *)

(* The texts the program sends are short. *)
stadef TEXT_CHARS = 47
typedef ShortText = [n:nat | n <= TEXT_CHARS] string(n)
(* The words of the longest one, with its count. *)
stadef TEXT_WORDS = 13

fun put_head{m,z:nat | m + 2 <= OUTPUT_WORDS; z <= 64}(
    out: !OutputBytes,
    m: int(m),
    object: Word,
    number: natLt(16),
    words: int(z)
):<!wrt> void
fun put_word{m:nat | m < OUTPUT_WORDS}(out: !OutputBytes, m: int(m), w: Word):<!wrt> void
fun put_text{m:nat | m + TEXT_WORDS <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    s: ShortText
):<!wrt> [r:nat | m < r; r <= m + TEXT_WORDS] int(r)
