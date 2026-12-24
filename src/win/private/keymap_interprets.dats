#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "win/private/byte_bits.hats"

staload "mem.sats"
staload "win/key_symbol.sats"
staload "win/private/keymap_text.sats"
staload "win/private/symbol_names.sats"
staload "win/private/keymap_index.sats"
staload "win/private/keymap_modifiers.sats"
staload "win/private/keymap_interprets.sats"
#include "mem_array.hats"

macdef INTERPRET_ROOM = 256

(* What an interpretation is before its statement says more: the map can change it (interpret.repeat). *)
typedef InterpretDefaults = @{
    first_only = bool,
    repeats = bool
}

fn interpret_none():<> Interpret =
    @{
        symbol = 0,
        matching = MatchAnyOrNone(),
        mods = 0,
        virtual = ~1,
        first_only = false,
        repeats = false
    }

implement interprets_make() = mem_array_make_elt<Interpret>(i2sz(INTERPRET_ROOM), interpret_none())

implement interprets_free(interprets) = mem_array_free<Interpret>(interprets, i2sz(INTERPRET_ROOM))

(* ---- One statement ---- *)

fn matching_named{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> Matching =
    if word_is(text, at, size, "noneof") then
        MatchNone()
    else if word_is(text, at, size, "anyofornone") then
        MatchAnyOrNone()
    else if word_is(text, at, size, "anyof") then
        MatchAny()
    else if word_is(text, at, size, "allof") then
        MatchAll()
    else
        MatchExactly()

(* The condition after a symbol, from i on: AnyOf(all), Any, which is the same, or modifiers that the key must
   have exactly. *)
typedef ConditionRead(i:int,e:int) = [x:nat | i <= x; x <= e] @{
    matching = Matching,
    mods = ByteValue,
    next = int(x)
}

fn condition_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    virtuals: !VirtualModifiers(m),
    text: !BufN(m),
    i: int(i),
    e: int(e)
):<> ConditionRead(i, e) = let
    val word = token(text, i, e)
    val paren = token(text, word.next, e)
in
    if paren.mark = CHAR_LPAREN then let
        val inside = modifiers_read(virtuals, text, paren.next, e)
        val after = mark_after(text, inside.next, e, CHAR_RPAREN)
    in
        @{
            matching = matching_named(text, word.at, word.size),
            mods = inside.held.real,
            next = after.next
        }
    end else if word_is(text, word.at, word.size, "any") then
        @{matching = MatchAny(), mods = 255, next = word.next}
    else let
        val named = modifiers_read(virtuals, text, i, e)
    in
        @{matching = MatchExactly(), mods = named.held.real, next = named.next}
    end
end

(* The condition after a symbol: + and the condition, or none, which fits every key. *)
fn condition_after{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    virtuals: !VirtualModifiers(m),
    text: !BufN(m),
    i: int(i),
    e: int(e)
):<> ConditionRead(i, e) = let
    val plus = token(text, i, e)
in
    if plus.mark = CHAR_PLUS then
        condition_read(virtuals, text, plus.next, e)
    else
        @{matching = MatchAnyOrNone(), mods = 255, next = i}
end

(* The field of an interpretation that a word names, and what the word at value says of it. *)
fn field_said{m:nat | m <= SZ_MAX}{a,l,b,k:nat | a + l <= m; b + k <= m}(
    virtuals: !VirtualModifiers(m),
    text: !BufN(m),
    at: int(a),
    size: int(l),
    value: int(b),
    value_size: int(k),
    said: &Interpret >> _
):<!wrt> void =
    if word_is(text, at, size, "repeat") then
        said.repeats := word_is_yes(text, value, value_size)
    else if word_is(text, at, size, "usemodmapmods") orelse word_is(text, at, size, "usemodmap")
    then
        said.first_only :=
            (word_is(text, value, value_size, "level1")
                orelse word_is(text, value, value_size, "levelone"))
    else if word_is(text, at, size, "virtualmodifier") orelse word_is(text, at, size, "virtualmod")
    then
        said.virtual := virtual_named(virtuals, text, value, value_size)
    else
        ()

(* One field = value; from i on. The place after it. *)
fn field_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i < e}(
    virtuals: !VirtualModifiers(m),
    text: !BufN(m),
    i: int(i),
    e: int(e),
    said: &Interpret >> _
):<!wrt> [x:nat | i < x; x <= e] int(x) = let
    val word = token(text, i, e)
    val equal = token(text, word.next, e)
    val value = token(text, equal.next, e)
    val () = field_said(virtuals, text, word.at, word.size, value.at, value.size, said)
    val after = mark_after(text, word.next, e, CHAR_SEMICOLON)
in
    after.next
end

fun fields_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    virtuals: !VirtualModifiers(m),
    text: !BufN(m),
    i: int(i),
    e: int(e),
    said: &Interpret >> _
):<!wrt> void =
    if i < e then let
        val next = field_read(virtuals, text, i, e, said)
    in
        fields_read(virtuals, text, next, e, said)
    end

(* The symbol of an interpretation: 0 for any. *)
fn symbol_said{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> SymbolRead =
    if word_is(text, at, size, "any") then
        0
    else
        symbol_named(text, at, size)

(* The interpretation whose symbol i is at, put into row count; one of a symbol the program has no number
   for is left out. How many there are then. *)
fn interpret_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}{n:nat | n <= INTERPRETS}(
    virtuals: !VirtualModifiers(m),
    text: !BufN(m),
    i: int(i),
    e: int(e),
    interprets: !Interprets,
    count: int(n),
    defaults: InterpretDefaults
):<!wrt> InterpretCount = let
    val word = token(text, i, e)
    val symbol = symbol_said(text, word.at, word.size)
    val condition = condition_after(virtuals, text, word.next, e)
    val open_ = mark_after(text, condition.next, e, CHAR_LBRACE)
    val close = mark_after(text, open_.next, e, CHAR_RBRACE)
    var said: Interpret = @{
        symbol = (if symbol < 0 then 0 else symbol): KeySymbol,
        matching = condition.matching,
        mods = condition.mods,
        virtual = ~1,
        first_only = defaults.first_only,
        repeats = defaults.repeats
    }
    val () = fields_read(virtuals, text, open_.next, close.at, said)
in
    if symbol < 0 then
        count
    else if count < INTERPRET_ROOM then let
        val () = interprets[count] := said
    in
        count + 1
    end else
        count
end

(* interpret.repeat = True; what the next ones are, from after the dot on. *)
fn defaults_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    virtuals: !VirtualModifiers(m),
    text: !BufN(m),
    i: int(i),
    e: int(e),
    defaults: InterpretDefaults
):<!wrt> InterpretDefaults = let
    var said: Interpret = interpret_none()
    val () = said.first_only := defaults.first_only
    val () = said.repeats := defaults.repeats
    val () = fields_read(virtuals, text, i, e, said)
in
    @{first_only = said.first_only, repeats = said.repeats}
end

(* ---- The section ---- *)

fun statements_from
    {m,e:nat | e <= m; m <= SZ_MAX}
    {i:nat | i <= e}
    {n:nat | n <= INTERPRETS}
    .<e-i>.
(
    virtuals: !VirtualModifiers(m),
    text: !BufN(m),
    i: int(i),
    e: int(e),
    interprets: !Interprets,
    count: int(n),
    defaults: InterpretDefaults
):<!wrt> InterpretCount =
    if i < e then let
        val word = token(text, i, e)
        val stop = mark_after(text, word.next, e, CHAR_SEMICOLON)
    in
        if word_is(text, word.at, word.size, "interpret") then let
            val dot = token(text, word.next, stop.at)
        in
            if dot.mark = CHAR_DOT then let
                val more = defaults_read(virtuals, text, dot.next, stop.at, defaults)
            in
                statements_from(virtuals, text, stop.next, e, interprets, count, more)
            end else let
                val more =
                    interpret_read(virtuals, text, word.next, stop.at, interprets, count, defaults)
            in
                statements_from(virtuals, text, stop.next, e, interprets, more, defaults)
            end
        end else if word_is(text, word.at, word.size, "virtual_modifiers") then let
            val next = virtual_declared(virtuals, text, word.next, e)
        in
            statements_from(virtuals, text, next, e, interprets, count, defaults)
        end else
            statements_from(virtuals, text, stop.next, e, interprets, count, defaults)
    end else
        count

implement interprets_read(text, compat, virtuals, interprets) =
    statements_from(
        virtuals,
        text,
        compat.from,
        compat.upto,
        interprets,
        0,
        @{first_only = false, repeats = false}
    )

(* ---- What a symbol is interpreted as ---- *)

fn mods_match(matching: Matching, named: ByteValue, mods: ByteValue):<> bool = let
    val both = byte_and(named, mods)
in
    case+ matching of
    | MatchExactly() => named = mods
    | MatchAll() => both = named
    | MatchNone() => both = 0
    | MatchAny() => both > 0
    | MatchAnyOrNone() => mods = 0 orelse both > 0
end

(* How far an interpretation is from the most particular one. *)
fn matching_order(matching: Matching):<> natLt(5) =
    case+ matching of
    | MatchExactly() => 0
    | MatchAll() => 1
    | MatchNone() => 2
    | MatchAny() => 3
    | MatchAnyOrNone() => 4

macdef ORDER_NONE = 10

fn interpret_order(
    one: Interpret,
    symbol: SymbolRead,
    place: SymbolPlace,
    mods: ByteValue
):<> natLte(10) = let
    val seen = (
        case+ place of
        | FirstPlace() => mods
        | FirstLevel() => mods
        | OtherPlace() => if one.first_only then 0 else mods
    ): ByteValue
in
    if one.symbol <> 0 andalso one.symbol <> symbol then
        ORDER_NONE
    else if mods_match(one.matching, one.mods, seen) then
        ((if one.symbol = 0 then 5 else 0): natLte(5)) + matching_order(one.matching)
    else
        ORDER_NONE
end

fun best_from{n,k:nat | k <= n; n <= INTERPRETS}{b:int | ~1 <= b; b < n} .<n-k>. (
    interprets: !Interprets,
    n: int(n),
    k: int(k),
    symbol: SymbolRead,
    place: SymbolPlace,
    mods: ByteValue,
    best: int(b),
    order: natLte(10)
):<> [r:int | ~1 <= r; r < n] int(r) =
    if k < n then let
        val next = interpret_order(interprets[k], symbol, place, mods)
    in
        if next < order then
            best_from(interprets, n, k + 1, symbol, place, mods, k, next)
        else
            best_from(interprets, n, k + 1, symbol, place, mods, best, order)
    end else
        best

implement interpret_of(interprets, count, symbol, place, mods) =
    best_from(interprets, count, 0, symbol, place, mods, ~1, ORDER_NONE)
