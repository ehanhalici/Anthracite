(* Keyboard maps (win/keymap.sats) against the answers of libxkbcommon in tests/win/data: the symbol of every
   key under all 256 states of the modifiers and in every layout, one number beyond the last layout too; the text
   it types; whether it repeats. The maps are those compositors send for the layouts of the program's users,
   with symbols by number and by name, and two no keyboard has: every way to write a key, and every letter that
   has a capital.
   Then maps that are none: one cut at every length, thousands with some bytes changed, one of brackets only,
   numbers no int holds. None may do more than be refused, and nothing may be left behind.
   With a map and its answers named, only that pair is looked at; with a map alone, reading it is timed. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
#include "support/test_clock.hats"
#include "./keyboard_data.hats"
staload "win/input.sats"
staload "win/key_symbol.sats"
staload "win/keymap.sats"
staload "win/typing.sats"

#define KEYS 1024
#define STATES 256
#define HEAD_BYTES 134
#define ANSWER_BYTES 12

(* ---- The answers to a map ---- *)

(* The bits of the state that the mask has, next to one another: the number of a set of the modifiers that
   matter. place is what the next of them counts, number what those before it came to. *)
fun set_number{b:nat | b <= 8} .<8-b>. (
    state: Nat,
    mask: Nat,
    b: int(b),
    place: Nat,
    number: Nat
): Nat =
    if b < 8 then (
        if mask % 2 = 0 then
            set_number(state / 2, mask / 2, b + 1, place, number)
        else
            set_number(
                state / 2,
                mask / 2,
                b + 1,
                place + place,
                (if state % 2 = 1 then number + place else number)
            )
    ) else
        number

(* How many sets those are; sets counts those of the bits before b. *)
fun sets_of{b:nat | b <= 8} .<8-b>. (mask: Nat, b: int(b), sets: Nat): Nat =
    if b < 8 then
        sets_of(mask / 2, b + 1, (if mask % 2 = 1 then sets + sets else sets))
    else
        sets

(* Whether the key gives the symbol and types the bytes of the answer at a. *)
fn answer_wrong{n:nat}(
    map: !Keymap,
    data: !BufN(n),
    a: Nat,
    key: KeyCode,
    state: ModifierState,
    layout: Nat,
    text: !BufN(KEY_TEXT_BYTES)
): Nat = let
    val symbol = keymap_symbol(map, key, state, layout)
    var typing: Typing = typing_none()
    val (_, count) = typing_key(typing, symbol, state, text)
    val ok =
        symbol = long_at(data, a)
            andalso count = byte_at(data, a + 4)
            andalso bytes_same(data, a + 5, text, count, 0)
    val () =
        if not(ok) then
            println!(
                "event=keymap_wrong key=",
                key,
                " state=",
                state,
                " layout=",
                layout,
                " symbol=",
                symbol,
                " expected=",
                long_at(data, a),
                " bytes=",
                count,
                " expected=",
                byte_at(data, a + 4)
            )
in
    test_miss(ok)
end

fun states_wrong{n:nat}{s:nat | s <= STATES} .<STATES-s>. (
    map: !Keymap,
    data: !BufN(n),
    row: Nat,
    key: KeyCode,
    layout: Nat,
    s: int(s),
    text: !BufN(KEY_TEXT_BYTES),
    wrong: Nat
): Nat =
    if s < STATES then let
        val set = set_number(s, byte_at(data, row + 3), 0, 1, 0)
        val answer = word_at(data, row + 4 + 2 * set)
        val one = answer_wrong(map, data, HEAD_BYTES + ANSWER_BYTES * answer, key, s, layout, text)
    in
        states_wrong(map, data, row, key, layout, s + 1, text, wrong + one)
    end else
        wrong

(* A key the answers have no row for gives no symbol. *)
fun silent_wrong{s:nat | s <= STATES} .<STATES-s>. (
    map: !Keymap,
    key: KeyCode,
    layout: Nat,
    s: int(s),
    wrong: Nat
): Nat =
    if s < STATES then let
        val symbol = keymap_symbol(map, key, s, layout)
        val () =
            if symbol > 0 then
                println!(
                    "event=keymap_not_silent key=",
                    key,
                    " state=",
                    s,
                    " layout=",
                    layout,
                    " symbol=",
                    symbol
                )
    in
        silent_wrong(map, key, layout, s + 1, wrong + test_miss(symbol = 0))
    end else
        wrong

(* The keys from key on in every layout from layout on; row is the place of the next row of the answers. *)
fun keys_wrong{n:nat}{k,g,l:nat | k <= KEYS; l <= g} .<KEYS-k,g-l>. (
    map: !Keymap,
    data: !BufN(n),
    row: Nat,
    key: int(k),
    layouts: int(g),
    layout: int(l),
    text: !BufN(KEY_TEXT_BYTES),
    wrong: Nat
): Nat =
    if key < KEYS then (
        if layout < layouts then (
            if word_at(data, row) = key andalso byte_at(data, row + 2) = layout then
                keys_wrong(
                    map,
                    data,
                    row + 4 + 2 * sets_of(byte_at(data, row + 3), 0, 1),
                    key,
                    layouts,
                    layout + 1,
                    text,
                    states_wrong(map, data, row, key, layout, 0, text, wrong)
                )
            else
                keys_wrong(
                    map,
                    data,
                    row,
                    key,
                    layouts,
                    layout + 1,
                    text,
                    silent_wrong(map, key, layout, 0, wrong)
                )
        ) else
            keys_wrong(map, data, row, key + 1, layouts, 0, text, wrong)
    ) else let
        val () = if row <> bufn_len(data) then println!("event=keymap_rows_left at=", row)
    in
        wrong + test_miss(row = bufn_len(data))
    end

fun bit_of{b:nat | b <= 8} .<b>. (byte: Nat, b: int(b)): bool =
    if b > 0 then
        bit_of(byte / 2, b - 1)
    else
        byte % 2 = 1

fn same(a: bool, b: bool): bool = if a then b else not(b)

fun repeats_wrong{n:nat}{k:nat | k <= KEYS} .<KEYS-k>. (
    map: !Keymap,
    data: !BufN(n),
    key: int(k),
    wrong: Nat
): Nat =
    if key < KEYS then let
        val told = bit_of(byte_at(data, 6 + key / 8), key % 8)
        val ok = same(keymap_repeats(map, key), told)
        val () = if not(ok) then println!("event=keymap_repeat_wrong key=", key, " expected=", told)
    in
        repeats_wrong(map, data, key + 1, wrong + test_miss(ok))
    end else
        wrong

fn map_wrong{n:nat}(map: !Keymap, data: !BufN(n)): Nat = let
    val text = bufn_make(KEY_TEXT_BYTES)
    val layouts = word_at(data, 0)
    val rows = HEAD_BYTES + ANSWER_BYTES * word_at(data, 2)
    val wrong = keys_wrong(map, data, rows, 0, layouts, 0, text, 0)
    val () = bufn_free(text)
in
    repeats_wrong(map, data, 0, wrong) + test_miss(layouts > 0)
end

fn fault_name(fault: KeymapFault): string =
    case+ fault of
    | KeymapTooLong() => "too_long"
    | KeymapMalformed() => "malformed"
    | KeymapWithoutKeys() => "without_keys"

fn text_wrong{m,n:nat}(text: !BufN(m), data: !BufN(n)): Nat =
    case+ keymap_read(text, bufn_len(text)) of
    | ~KeymapReady(map) => let
            val wrong = map_wrong(map, data)
            val () = keymap_free(map)
        in
            wrong
        end
    | ~KeymapRefused(fault) => let
            val () = println!("event=keymap_refused fault=", fault_name(fault))
        in
            1
        end

fn pair_wrong(map_path: string, answers_path: string): Nat = let
    val live = mem_live()
    val text = data_read(map_path)
    val data = data_read(answers_path)
    val wrong = text_wrong(text, data)
    val () = bufn_free(text)
    val () = bufn_free(data)
    val left = test_miss(mem_live() = live)
    val () = println!("event=keymap_contract map=", map_path, " errors=", wrong, " left=", left)
in
    wrong + left
end

fn layouts_wrong(): Nat =
    pair_wrong("us.xkb", "us.answers")
        + pair_wrong("us_intl.xkb", "us_intl.answers")
        + pair_wrong("tr.xkb", "tr.answers")
        + pair_wrong("tr_f.xkb", "tr_f.answers")
        + pair_wrong("tr_alt.xkb", "tr_alt.answers")
        + pair_wrong("tr_intl.xkb", "tr_intl.answers")
        + pair_wrong("ara.xkb", "ara.answers")
        + pair_wrong("de.xkb", "de.answers")
        + pair_wrong("fr.xkb", "fr.answers")
        + pair_wrong("tr_ara.xkb", "tr_ara.answers")
        + pair_wrong("us_tr.xkb", "us_tr.answers")
        + pair_wrong("tr_names.xkb", "tr_names.answers")
        + pair_wrong("ara_names.xkb", "ara_names.answers")
        + pair_wrong("mixed.xkb", "mixed.answers")
        + pair_wrong("capitals.xkb", "capitals.answers")

(* ---- The map of the program itself ---- *)

(* The states without Control, Alt and the modifiers above them: what a compositor's map has besides (the
   terminals of the kernel on the function keys, a fifth level on the keypad) is not in the program's. *)
fun own_states_wrong{s:nat | s <= STATES} .<STATES-s>. (
    own: !Keymap,
    map: !Keymap,
    key: KeyCode,
    s: int(s),
    wrong: Nat
): Nat =
    if s < STATES then let
        val told = keymap_symbol(own, key, s, 0)
        val expected = keymap_symbol(map, key, s, 0)
        val plain = (s / 4) % 4 = 0 andalso s / 32 = 0
        val ok = (if plain then told = expected else true): bool
        val () =
            if not(ok) then
                println!(
                    "event=keymap_us_wrong key=",
                    key,
                    " state=",
                    s,
                    " symbol=",
                    told,
                    " expected=",
                    expected
                )
    in
        own_states_wrong(own, map, key, s + 1, wrong + test_miss(ok))
    end else
        wrong

(* The keys of a keyboard of 105 keys: codes 9 to 135 without the holes between them. Of the others the
   program's map says nothing. *)
fn is_own_key(key: Nat): bool =
    (key >= 9 andalso key <= 91)
        orelse (key >= 94 andalso key <= 96)
        orelse (key >= 104 andalso key <= 119 andalso key <> 109)
        orelse key = 127
        orelse (key >= 133 andalso key <= 135)

fun own_keys_wrong{k:nat | k <= KEYS} .<KEYS-k>. (
    own: !Keymap,
    map: !Keymap,
    key: int(k),
    wrong: Nat
): Nat =
    if key < KEYS then (
        if is_own_key(key) then let
            val repeats = test_miss(same(keymap_repeats(own, key), keymap_repeats(map, key)))
            val () = if repeats > 0 then println!("event=keymap_us_repeat_wrong key=", key)
        in
            own_keys_wrong(own, map, key + 1, own_states_wrong(own, map, key, 0, wrong + repeats))
        end else
            own_keys_wrong(own, map, key + 1, silent_wrong(own, key, 0, 0, wrong))
    ) else
        wrong

fn own_map_wrong(): Nat = let
    val live = mem_live()
    val text = data_read("us.xkb")
    val own = keymap_us()
    val wrong = (
        case+ keymap_read(text, bufn_len(text)) of
        | ~KeymapReady(map) => let
                val wrong = own_keys_wrong(own, map, 0, 0)
                val () = keymap_free(map)
            in
                wrong
            end
        | ~KeymapRefused(_) => 1
    ): Nat
    val () = keymap_free(own)
    val () = bufn_free(text)
in
    wrong + test_miss(mem_live() = live)
end

(* ---- Broken maps ---- *)

(* What reading comes to. A map that is read is asked for every key, and set free. *)
datatype Outcome =
    | OutcomeRead
    | OutcomeTooLong
    | OutcomeMalformed
    | OutcomeWithoutKeys

fn outcome_refused(fault: KeymapFault): Outcome =
    case+ fault of
    | KeymapTooLong() => OutcomeTooLong()
    | KeymapMalformed() => OutcomeMalformed()
    | KeymapWithoutKeys() => OutcomeWithoutKeys()

fun keys_asked{k:nat | k <= KEYS} .<KEYS-k>. (
    map: !Keymap,
    key: int(k),
    state: ModifierState
): void =
    if key < KEYS then let
        val _ (* any symbol will do *) = keymap_symbol(map, key, state, key % 7)
        val _ (* any answer will do *) = keymap_repeats(map, key)
    in
        keys_asked(map, key + 1, state)
    end

fn outcome{m,n:nat | n <= m}(text: !BufN(m), n: int(n)): Outcome =
    case+ keymap_read(text, n) of
    | ~KeymapReady(map) => let
            val () = keys_asked(map, 0, 0)
            val () = keys_asked(map, 0, 255)
            val () = keymap_free(map)
        in
            OutcomeRead()
        end
    | ~KeymapRefused(fault) => outcome_refused(fault)

fn is_read(o: Outcome): bool =
    case+ o of
    | OutcomeRead() => true
    | OutcomeTooLong() => false
    | OutcomeMalformed() => false
    | OutcomeWithoutKeys() => false

fn is_malformed(o: Outcome): bool =
    case+ o of
    | OutcomeRead() => false
    | OutcomeTooLong() => false
    | OutcomeMalformed() => true
    | OutcomeWithoutKeys() => false

fn is_too_long(o: Outcome): bool =
    case+ o of
    | OutcomeRead() => false
    | OutcomeTooLong() => true
    | OutcomeMalformed() => false
    | OutcomeWithoutKeys() => false

fn is_without_keys(o: Outcome): bool =
    case+ o of
    | OutcomeRead() => false
    | OutcomeTooLong() => false
    | OutcomeMalformed() => false
    | OutcomeWithoutKeys() => true

(* The lengths at which the map, cut there, is not refused as malformed. *)
fun cuts_read{m,n:nat | n <= m} .<n>. (text: !BufN(m), n: int(n), read: Nat): Nat =
    if n > 0 then
        cuts_read(text, n - 1, read + test_miss(is_malformed(outcome(text, n - 1))))
    else
        read

(* The end of a map is "};" and an end of the line: whole without the last two of them, too. *)
fn cuts_wrong(path: string): Nat = let
    val live = mem_live()
    val text = data_read(path)
    val read = cuts_read(text, bufn_len(text), 0)
    val () = bufn_free(text)
    val () = println!("event=keymap_cut_contract map=", path, " read=", read)
in
    test_miss(read <= 2) + test_miss(mem_live() = live)
end

(* The numbers of a linear congruence: the same changes at every run. *)
fn next_random(seed: natLt(65536)): natLt(65536) = (seed * 25173 + 13849) % 65536

(* One byte of n becomes another: one of those the text is made of, or any. *)
fn byte_changed{m,n:nat | n <= m}(text: !BufN(m), n: int(n), seed: natLt(65536)): natLt(65536) = let
    val high = next_random(seed)
    val low = next_random(high)
    val what = next_random(low)
    val at = (high % 1024) * 1024 + low / 64
in
    if n > 0 then let
        val from = at % n
        val value = (
            if what % 4 = 0 then
                what / 256
            else
                bufn_get(text, (at / 3) % n)
        ): natLt(256)
        val () = bufn_set(text, from, value)
    in
        what
    end else
        what
end

fun bytes_changed{m,n,k:nat | n <= m} .<k>. (
    text: !BufN(m),
    n: int(n),
    k: int(k),
    seed: natLt(65536)
): natLt(65536) =
    if k > 0 then
        bytes_changed(text, n, k - 1, byte_changed(text, n, seed))
    else
        seed

(* rounds copies of the map, each with one byte to sixteen changed; how many of them were read. *)
fun changes_read{m,n,r:nat | n <= m} .<r>. (
    whole: !BufN(m),
    text: !BufN(m),
    n: int(n),
    rounds: int(r),
    seed: natLt(65536),
    read: Nat
): Nat =
    if rounds > 0 then let
        val () = bufn_copy(text, 0, whole, 0, n)
        val next = bytes_changed(text, n, 1 + rounds % 16, seed)
        val told = (if is_read(outcome(text, n)) then 1 else 0): natLte(1)
    in
        changes_read(whole, text, n, rounds - 1, next, read + told)
    end else
        read

fn whole_changed{m,r:nat}(whole: !BufN(m), rounds: int(r)): Nat = let
    val room = bufn_capacity(whole)
in
    if room > 0 then let
        val text = bufn_make(room)
        val read = changes_read(whole, text, bufn_len(whole), rounds, 1, 0)
        val () = bufn_free(text)
    in
        read
    end else
        0
end

fn changes_wrong{r:nat}(path: string, rounds: int(r)): Nat = let
    val live = mem_live()
    val whole = data_read(path)
    val there = bufn_len(whole) > 0
    val read = whole_changed(whole, rounds)
    val () = bufn_free(whole)
    val () = println!("event=keymap_change_contract map=", path, " rounds=", rounds, " read=", read)
in
    test_miss(there) + test_miss(mem_live() = live)
end

(* ---- Maps written here ---- *)

fun filled{m,i:nat | i <= m} .<m-i>. (
    text: !BufN(m),
    i: int(i),
    m: int(m),
    byte: natLt(256)
): void =
    if i < m then let
        val () = bufn_set(text, i, byte)
    in
        filled(text, i + 1, m, byte)
    end

(* A text of n times the same byte. *)
fn outcome_of_fill{n:pos}(n: int(n), byte: natLt(256)): Outcome = let
    val text = bufn_make(n)
    val () = filled(text, 0, n, byte)
    val told = outcome(text, n)
    val () = bufn_free(text)
in
    told
end

fun pushed{n:nat} .<n>. (b: &Buf >> Buf, n: int(n), text: string): void =
    if n > 0 then let
        val () = buf_push_cstr(b, text)
    in
        pushed(b, n - 1, text)
    end

(* A whole map, one key of which has n brackets in one another. *)
fn outcome_nested{n:nat}(n: int(n), open_: string, close: string): Outcome = let
    var b: Buf = buf_make(1024)
    val () = buf_push_cstr(
        b,
        "xkb_keymap { xkb_keycodes { <A>=9; <B>=10; }; xkb_symbols { \
key <A> { [a] }; key <B> { "
    )
    val () = pushed(b, n, open_)
    val () = pushed(b, n, close)
    val () = buf_push_cstr(b, " }; }; };")
    val bytes = buf_index_open(b)
    val told = outcome(bytes, bufn_len(bytes))
    val () = bufn_free(bytes)
in
    told
end

(* A whole map with n empty sections. *)
fn outcome_sections{n:nat}(n: int(n)): Outcome = let
    var b: Buf = buf_make(1024)
    val () = buf_push_cstr(b, "xkb_keymap {")
    val () = pushed(b, n, "xkb_types{}")
    val () = buf_push_cstr(b, "};")
    val bytes = buf_index_open(b)
    val told = outcome(bytes, bufn_len(bytes))
    val () = bufn_free(bytes)
in
    told
end

fn read_text(text: string): KeymapRead = let
    var b: Buf = buf_make(1024)
    val () = buf_push_cstr(b, text)
    val bytes = buf_index_open(b)
    val read = keymap_read(bytes, bufn_len(bytes))
    val () = bufn_free(bytes)
in
    read
end

fn outcome_of(text: string): Outcome =
    case+ read_text(text) of
    | ~KeymapReady(map) => let
            val () = keymap_free(map)
        in
            OutcomeRead()
        end
    | ~KeymapRefused(fault) => outcome_refused(fault)

(* The symbol of the key of that code, ~1 when the map is refused. *)
fn symbol_of(text: string, key: KeyCode, state: ModifierState, layout: Nat): int =
    case+ read_text(text) of
    | ~KeymapReady(map) => let
            val symbol = keymap_symbol(map, key, state, layout)
            val () = keymap_free(map)
        in
            symbol
        end
    | ~KeymapRefused(_) => ~1

fn faults_wrong(): Nat = let
    val live = mem_live()
    (* empty, blank, no map, a map of nothing *)
    val a = test_miss(is_malformed(outcome_of("")))
    val b = test_miss(is_malformed(outcome_of(" \n\t")))
    val c = test_miss(is_malformed(outcome_of("xkb_keymap")))
    val d = test_miss(is_without_keys(outcome_of("xkb_keymap { };")))
    (* a name no list has is a key without that symbol, not a refusal *)
    val e = test_miss(is_without_keys(outcome_of("xkb_keymap { xkb_keycodes { <A>=9; }; \
xkb_symbols { key <A> { [ no_such_symbol ] }; }; };")))
    (* a comment and a string without an end, one bracket closed by another *)
    val f = test_miss(is_malformed(outcome_of("xkb_keymap { // };")))
    val g = test_miss(is_malformed(outcome_of("xkb_keymap { xkb_types \"x { }; };")))
    val h = test_miss(is_malformed(outcome_of("xkb_keymap { ( } ); };")))
    (* the brackets deepest, and texts of the longest length and one more *)
    val i = test_miss(is_malformed(outcome_of_fill(1048576, 0x7B)))
    val j = test_miss(is_malformed(outcome_of_fill(1048576, 0x5B)))
    val k = test_miss(is_malformed(outcome_of_fill(1048576, 0x20)))
    val l = test_miss(is_too_long(outcome_of_fill(1048577, 0x20)))
    val m = test_miss(is_read(outcome_nested(500000, "{", "}")))
    val n = test_miss(is_read(outcome_nested(500000, "[", "]")))
    val o = test_miss(is_malformed(outcome_nested(500000, "{", "")))
    (* reading takes no more of the stack for more sections *)
    val p = test_miss(is_without_keys(outcome_sections(95000)))
    val left = test_miss(mem_live() = live)
    val wrong = a + b + c + d + e + f + g + h + i + j + k + l + m + n + o + p + left
in
    wrong
end

#define NUMBERS_MAP "xkb_keymap { xkb_keycodes { minimum = 99999999999999999999; <A>=9; \
<B>=99999999999999999999; <C>=4294967305; <D>=1024; <E>=1023; <F>=0xFFFFFFFFFFFFFFFFFFFFFFFFF; }; \
xkb_types { type \"T\" { modifiers=Shift; map[Shift]=4294967298; }; }; \
xkb_symbols { key <A> { type=\"T\", [a, b] }; key <B> { [b] }; key <C> { [c] }; key <D> { [d] }; \
key <E> { symbols[4294967297]=[f], symbols[1]=[0x65] }; key <F> { [g] }; \
key <A> { symbols[2]=[0xFFFFFFFFFFFFFFFFFFFFFFFF, U99999999999999999999, 0x100000061] }; }; };"

(* Numbers beyond an int name no key, level, layout or symbol: they do not come back around as small ones. *)
fn numbers_wrong(): Nat =
    test_miss(symbol_of(NUMBERS_MAP, 9, 0, 0) = 0)
        + test_miss(symbol_of(NUMBERS_MAP, 9, 1, 1) = 0)
        + test_miss(symbol_of(NUMBERS_MAP, 1023, 0, 0) = 0x65)
        + test_miss(symbol_of(NUMBERS_MAP, 0, 0, 0) = 0)

(* ---- Time ---- *)

fun rounds_read{m,n,r:nat | n <= m} .<r>. (text: !BufN(m), n: int(n), rounds: int(r)): void =
    if rounds > 0 then let
        val () = (
            case+ keymap_read(text, n) of
            | ~KeymapReady(map) => keymap_free(map)
            | ~KeymapRefused(_) => ()
        )
    in
        rounds_read(text, n, rounds - 1)
    end

fun symbols_asked{r:nat} .<r>. (map: !Keymap, rounds: int(r), sum: Nat): Nat =
    if rounds > 0 then let
        val key = 9 + rounds % 100
        val state = (rounds / 100) % 256
        val symbol = keymap_symbol(map, key, state, rounds % 2)
    in
        symbols_asked(map, rounds - 1, (sum + symbol) % 1048576)
    end else
        sum

#define READ_ROUNDS 1000
#define ASK_ROUNDS 100000000

fn timed(path: string): Nat = let
    val text = data_read(path)
    val n = bufn_len(text)
    val t0 = test_now()
    val () = rounds_read(text, n, READ_ROUNDS)
    val t1 = test_now()
    val () = println!(
        "event=keymap_read_time map=",
        path,
        " bytes=",
        n,
        " rounds=",
        READ_ROUNDS,
        " ns=",
        t1 - t0
    )
    val live = mem_live()
    val wrong = (
        case+ keymap_read(text, n) of
        | ~KeymapReady(map) => let
                val held = mem_live() - live
                val t2 = test_now()
                val sum = symbols_asked(map, ASK_ROUNDS, 0)
                val t3 = test_now()
                val () = println!(
                    "event=keymap_symbol_time rounds=",
                    ASK_ROUNDS,
                    " ns=",
                    t3 - t2,
                    " map_bytes=",
                    held,
                    " sum=",
                    sum
                )
                val () = keymap_free(map)
            in
                0
            end
        | ~KeymapRefused(_) => 1
    ): Nat
    val () = bufn_free(text)
in
    wrong
end

fn all_wrong(): Nat = let
    val layouts = layouts_wrong()
    val own = own_map_wrong()
    val () = println!("event=keymap_us_contract errors=", own)
    val faults = faults_wrong() + numbers_wrong()
    val () = println!("event=keymap_fault_contract errors=", faults)
    val cuts = cuts_wrong("us.xkb") + cuts_wrong("tr_names.xkb")
    val changes =
        changes_wrong("us_tr.xkb", 4000)
            + changes_wrong("tr_names.xkb", 2000)
            + changes_wrong("mixed.xkb", 4000)
    val () = println!("event=keymap_broken_contract errors=", cuts + changes)
in
    layouts + own + faults + cuts + changes
end

implement main0(argc, argv) = let
    val wrong = (
        if argc = 3 then
            pair_wrong(argv[1], argv[2])
        else if argc = 2 then
            timed(argv[1])
        else
            all_wrong()
    ): Nat
in
    if wrong > 0 then exit(1) else exit(0)
end
