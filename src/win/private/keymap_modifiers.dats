#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "win/private/byte_bits.hats"

staload "mem.sats"
staload "win/private/keymap_text.sats"
staload "win/private/keymap_modifiers.sats"
#include "mem_array.hats"

macdef VIRTUAL_COUNT = 32

fn no_modifiers():<> Modifiers = @{real = 0, beyond = false}

fn together(a: Modifiers, b: Modifiers):<> Modifiers =
    @{real = byte_or(a.real, b.real), beyond = (if a.beyond then true else b.beyond)}

(* ---- Virtual modifiers ---- *)

(* A place without a name has the size 0. *)
implement virtual_make{m}() =
    mem_array_make_elt<VirtualSlot(m)>(
        i2sz(VIRTUAL_COUNT),
        @{at = 0, size = 0, told = false, held = no_modifiers()}
    )

implement virtual_free{m}(virtuals) = mem_array_free<VirtualSlot(m)>(virtuals, i2sz(VIRTUAL_COUNT))

(* The place that has the name, or the first free one: places are given in order. *)
fun virtual_from
    {m:nat | m <= SZ_MAX}
    {a,l:nat | a + l <= m}
    {v:nat | v <= VIRTUAL_MODIFIERS}
    .<VIRTUAL_MODIFIERS-v>.
(
    virtuals: !VirtualModifiers(m),
    text: !BufN(m),
    at: int(a),
    size: int(l),
    v: int(v)
):<> VirtualRead =
    if v < VIRTUAL_COUNT then let
        val slot = virtuals[v]
    in
        if slot.size = 0 then
            v
        else if words_same(text, slot.at, slot.size, at, size) then
            v
        else
            virtual_from(virtuals, text, at, size, v + 1)
    end else
        ~1

implement virtual_named{m}(virtuals, text, at, size) = let
    val v = virtual_from(virtuals, text, at, size, 0)
in
    if v < 0 then
        ~1
    else let
        val slot = virtuals[v]
        val () = (
            if slot.size = 0 then
                virtuals[v] := @{at = at, size = size, told = false, held = no_modifiers()}
        )
    in
        v
    end
end

implement virtual_stands{m}(virtuals, v, held) =
    if v >= 0 then let
        val slot = virtuals[v]
    in
        virtuals[v] := @{
            at = slot.at,
            size = slot.size,
            told = true,
            held = together(slot.held, held)
        }
    end

(* What a virtual modifier stands for. One nothing gives a real modifier is one of its own. *)
fn virtual_held{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    virtuals: !VirtualModifiers(m),
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> Modifiers = let
    val v = virtual_from(virtuals, text, at, size, 0)
in
    if v < 0 then
        @{real = 0, beyond = true}
    else let
        val slot = virtuals[v]
    in
        if slot.told then
            slot.held
        else
            @{real = 0, beyond = true}
    end
end

(* ---- Sets ---- *)

fn numbered(bits: NumberRead):<> Modifiers =
    if bits < 0 then
        @{real = 0, beyond = true}
    else
        @{real = bits % 256, beyond = bits >= 256}

fn one(bit: ByteValue):<> Modifiers = @{real = bit, beyond = false}

fn modifier_word{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    virtuals: !VirtualModifiers(m),
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> Modifiers =
    if word_is(text, at, size, "shift") then
        one(1)
    else if word_is(text, at, size, "lock") then
        one(2)
    else if word_is(text, at, size, "control") then
        one(4)
    else if word_is(text, at, size, "mod1") then
        one(8)
    else if word_is(text, at, size, "mod2") then
        one(16)
    else if word_is(text, at, size, "mod3") then
        one(32)
    else if word_is(text, at, size, "mod4") then
        one(64)
    else if word_is(text, at, size, "mod5") then
        one(128)
    else if word_is(text, at, size, "none") then
        no_modifiers()
    else if word_is(text, at, size, "all") then
        one(255)
    else if word_number(text, at, size) >= 0 then
        numbered(word_number(text, at, size))
    else
        virtual_held(virtuals, text, at, size)

fun modifiers_from{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    virtuals: !VirtualModifiers(m),
    text: !BufN(m),
    i: int(i),
    e: int(e),
    held: Modifiers
):<> ModifiersRead(i, e) =
    if i < e then let
        val word = token(text, i, e)
    in
        case+ word.kind of
        | TokenWord() => let
                val more = together(held, modifier_word(virtuals, text, word.at, word.size))
                val plus = token(text, word.next, e)
            in
                if plus.mark = CHAR_PLUS then
                    modifiers_from(virtuals, text, plus.next, e, more)
                else
                    @{held = more, next = word.next}
            end
        | TokenKey() => @{held = held, next = i}
        | TokenText() => @{held = held, next = i}
        | TokenMark() => @{held = held, next = i}
        | TokenEnd() => @{held = held, next = i}
        | TokenBroken() => @{held = held, next = i}
    end else
        @{held = held, next = i}

implement modifiers_read(virtuals, text, i, e) =
    modifiers_from(virtuals, text, i, e, no_modifiers())

(* ---- Declarations ---- *)

implement virtual_declared{m,e}{i}(virtuals, text, i, e) = let
    fun names{i:nat | i <= e} .<e-i>. (
        virtuals: !VirtualModifiers(m),
        text: !BufN(m),
        i: int(i),
        e: int(e)
    ):<!wrt> [x:nat | i <= x; x <= e] int(x) =
        if i < e then let
            val word = token(text, i, e)
        in
            case+ word.kind of
            | TokenWord() => let
                    val v = virtual_named(virtuals, text, word.at, word.size)
                    val equal = token(text, word.next, e)
                in
                    if equal.mark = CHAR_EQUAL then let
                        val value = modifiers_read(virtuals, text, equal.next, e)
                        val () = virtual_stands{m}(virtuals, v, value.held)
                    in
                        names(virtuals, text, value.next, e)
                    end else
                        names(virtuals, text, word.next, e)
                end
            | TokenMark() =>
                if word.mark = CHAR_COMMA then
                    names(virtuals, text, word.next, e)
                else
                    word.next
            | TokenKey() => word.next
            | TokenText() => word.next
            | TokenEnd() => word.next
            | TokenBroken() => word.next
        end else
            i
in
    names(virtuals, text, i, e)
end
