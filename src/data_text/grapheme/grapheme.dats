#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/grapheme/grapheme.sats"

implement grapheme_initial() =
    @{
        previous = GControl(),
        regional = GraphemeRegionalEven(),
        emoji = EmojiNone(),
        conjunct = ConjunctNone()
    }

fun is_control(k: GraphemeClass): bool =
    case+ k of
    | GCR() => true
    | GLF() => true
    | GControl() => true
    | GOther() => false
    | GExtend() => false
    | GZWJ() => false
    | GRegional() => false
    | GPrepend() => false
    | GSpacing() => false
    | GL() => false
    | GV() => false
    | GT() => false
    | GLV() => false
    | GLVT() => false

fun hangul_left(k: GraphemeClass): bool =
    case+ k of
    | GL() => true
    | GV() => true
    | GLV() => true
    | GLVT() => true
    | GOther() => false
    | GCR() => false
    | GLF() => false
    | GControl() => false
    | GExtend() => false
    | GZWJ() => false
    | GRegional() => false
    | GPrepend() => false
    | GSpacing() => false
    | GT() => false

fun hangul_v(k: GraphemeClass): bool =
    case+ k of
    | GV() => true
    | GT() => true
    | GOther() => false
    | GCR() => false
    | GLF() => false
    | GControl() => false
    | GExtend() => false
    | GZWJ() => false
    | GRegional() => false
    | GPrepend() => false
    | GSpacing() => false
    | GL() => false
    | GLV() => false
    | GLVT() => false

fun is_tail(k: GraphemeClass): bool =
    case+ k of
    | GT() => true
    | GOther() => false
    | GCR() => false
    | GLF() => false
    | GControl() => false
    | GExtend() => false
    | GZWJ() => false
    | GRegional() => false
    | GPrepend() => false
    | GSpacing() => false
    | GL() => false
    | GV() => false
    | GLV() => false
    | GLVT() => false

fun hangul_join(a: GraphemeClass, b: GraphemeClass): bool =
    case+ a of
    | GL() => hangul_left(b)
    | GV() => hangul_v(b)
    | GLV() => hangul_v(b)
    | GT() => is_tail(b)
    | GLVT() => is_tail(b)
    | GOther() => false
    | GCR() => false
    | GLF() => false
    | GControl() => false
    | GExtend() => false
    | GZWJ() => false
    | GRegional() => false
    | GPrepend() => false
    | GSpacing() => false

fun is_attached(k: GraphemeClass): bool =
    case+ k of
    | GExtend() => true
    | GZWJ() => true
    | GSpacing() => true
    | GOther() => false
    | GCR() => false
    | GLF() => false
    | GControl() => false
    | GRegional() => false
    | GPrepend() => false
    | GL() => false
    | GV() => false
    | GT() => false
    | GLV() => false
    | GLVT() => false

fun is_lf(k: GraphemeClass): bool =
    case+ k of
    | GLF() => true
    | GCR() => false
    | GControl() => false
    | GOther() => false
    | GExtend() => false
    | GZWJ() => false
    | GRegional() => false
    | GPrepend() => false
    | GSpacing() => false
    | GL() => false
    | GV() => false
    | GT() => false
    | GLV() => false
    | GLVT() => false

fun crlf(a: GraphemeClass, b: GraphemeClass): bool =
    case+ a of
    | GCR() => is_lf(b)
    | GLF() => false
    | GControl() => false
    | GOther() => false
    | GExtend() => false
    | GZWJ() => false
    | GRegional() => false
    | GPrepend() => false
    | GSpacing() => false
    | GL() => false
    | GV() => false
    | GT() => false
    | GLV() => false
    | GLVT() => false

fun is_prepend(k: GraphemeClass): bool =
    case+ k of
    | GPrepend() => true
    | GOther() => false
    | GCR() => false
    | GLF() => false
    | GControl() => false
    | GExtend() => false
    | GZWJ() => false
    | GRegional() => false
    | GSpacing() => false
    | GL() => false
    | GV() => false
    | GT() => false
    | GLV() => false
    | GLVT() => false

fun is_regional(k: GraphemeClass): bool =
    case+ k of
    | GRegional() => true
    | GOther() => false
    | GCR() => false
    | GLF() => false
    | GControl() => false
    | GExtend() => false
    | GZWJ() => false
    | GPrepend() => false
    | GSpacing() => false
    | GL() => false
    | GV() => false
    | GT() => false
    | GLV() => false
    | GLVT() => false

fun regional_is_odd(parity: GraphemeRegionalParity): bool =
    case+ parity of
    | GraphemeRegionalEven() => false
    | GraphemeRegionalOdd() => true

fun regional_flip(parity: GraphemeRegionalParity): GraphemeRegionalParity =
    case+ parity of
    | GraphemeRegionalEven() => GraphemeRegionalOdd()
    | GraphemeRegionalOdd() => GraphemeRegionalEven()

fun is_emoji_joiner(k: EmojiContext): bool =
    case+ k of
    | EmojiJoiner() => true
    | EmojiBase() => false
    | EmojiNone() => false

fun is_consonant(k: ConjunctClass): bool =
    case+ k of
    | InConsonant() => true
    | InNone() => false
    | InExtend() => false
    | InLinker() => false

fun conjunct_joins(ctx: ConjunctContext, current: ConjunctClass): bool =
    case+ ctx of
    | ConjunctLinked() => is_consonant(current)
    | ConjunctNone() => false

fun boundary(state: GraphemeState, k: GraphemeClass, incb: ConjunctClass, emoji: bool): bool =
    if crlf(state.previous, k) then
        false
    else if is_control(state.previous) orelse is_control(k) then
        true
    else if hangul_join(state.previous, k) orelse is_attached(k) then
        false
    else if is_prepend(state.previous) orelse conjunct_joins(state.conjunct, incb) then
        false
    else if emoji andalso is_emoji_joiner(state.emoji) then
        false
    else if is_regional(k) andalso regional_is_odd(state.regional) then
        false
    else
        true

fun emoji_after_base(k: GraphemeClass): EmojiContext =
    case+ k of
    | GExtend() => EmojiBase()
    | GZWJ() => EmojiJoiner()
    | GOther() => EmojiNone()
    | GCR() => EmojiNone()
    | GLF() => EmojiNone()
    | GControl() => EmojiNone()
    | GRegional() => EmojiNone()
    | GPrepend() => EmojiNone()
    | GSpacing() => EmojiNone()
    | GL() => EmojiNone()
    | GV() => EmojiNone()
    | GT() => EmojiNone()
    | GLV() => EmojiNone()
    | GLVT() => EmojiNone()

fun emoji_continue(previous: EmojiContext, k: GraphemeClass): EmojiContext =
    case+ previous of
    | EmojiBase() => emoji_after_base(k)
    | EmojiJoiner() => EmojiNone()
    | EmojiNone() => EmojiNone()

(* Unicode 18 GB9c: Linker Extend* x Consonant; no preceding consonant
   is required. This deliberately differs from the Unicode 17 rule. *)
fun conjunct_next(previous: ConjunctContext, current: ConjunctClass): ConjunctContext =
    case+ current of
    | InNone() => ConjunctNone()
    | InConsonant() => ConjunctNone()
    | InExtend() => previous
    | InLinker() => ConjunctLinked()

implement grapheme_step(db, state, cp) = let
    val k = unicode_grapheme(db, cp)
    val incb = unicode_conjunct(db, cp)
    val emoji = unicode_pictographic(db, cp)
    val stop = boundary(state, k, incb, emoji)
    val emoji_state =
        if emoji then
            EmojiBase()
        else
            emoji_continue(state.emoji, k)
    val next = @{
        previous = k,
        regional = (
            if is_regional(k) then
                regional_flip(state.regional)
            else
                GraphemeRegionalEven()
        ),
        emoji = emoji_state,
        conjunct = conjunct_next(state.conjunct, incb)
    }
in
    @{boundary = stop, state = next}
end

(* The result holds n+1 flags (capacity c > n): every write is proven. *)
(* A scalar count is at most SZ_MAX: the three columns hold 4 * n bytes each and a buffer is a
   size, so the counter of a walk over the text cannot overflow. *)
fun text_count{n:nat}(text: !ScalarTextOf(n)): [n <= SZ_MAX] int(n) = let
    val+ ScalarText(values, starts, ends, count, errors) = text
    val capacity = bufn_capacity(values)
in
    count
end

fun segment{n,i,c:nat | i <= n; n < c; n <= SZ_MAX} .<n-i>. (
    db: !UnicodeDb,
    text: !ScalarTextOf(n),
    i: int(i),
    n: int(n),
    state: GraphemeState,
    result: !BufN(c)
): void =
    if i >= n then
        bufn_set(result, n, 1)
    else let
        val step = grapheme_step(db, state, scalar_value_at(text, i))
        val () = bufn_set(result, i, if step.boundary then 1 else 0)
    in
        segment(db, text, i + 1, n, step.state, result)
    end

implement grapheme_boundaries(db, text) = let
    val n = text_count(text)
    val result = bufn_make(n + 1)
    val () = segment(db, text, 0, n, grapheme_initial(), result)
in
    result
end
