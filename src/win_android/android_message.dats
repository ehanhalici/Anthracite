#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/screen_fit.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win/event_ring.sats"
staload "win/system_news.sats"
staload "win/touch.sats"
staload "win/text_field.sats"
staload "win_android/android_message.sats"

(* An event of the pointer at a place; ingress rejects a place out of range. *)
fn pointed{x,y:int}(kind: EvKind, button: ButtonRead, x: int(x), y: int(y)):<1> Told = let
    val event = @{
        kind = kind,
        x = event_px_read(x),
        y = event_px_read(y),
        button = button,
        mods = @{ctrl = false, shift = false, alt = false},
        key = 0,
        letter = 0
    }: WindowEvent
in
    ToldEvent(event)
end

fn surface_of{w,h,d:int}(w: int(w), h: int(h), density: int(d)):<1> Told =
    if w < 1 then
        ToldNonsense()
    else if h < 1 then
        ToldNonsense()
    else if w > PX_MAX_VALUE then
        ToldNonsense()
    else if h > PX_MAX_VALUE then
        ToldNonsense()
    else
        ToldSurface(@{density = density_nearest(density), w = w, h = h})

(* An event with a text: the length is one a text can have. *)
fn event_with_text{w:pos | w <= TOLD_BACK}{n:int}(kind: EvKind, what: int(w), n: int(n)):<1> Told =
    if n < 0 then
        ToldNonsense()
    else if n > PX_MAX_VALUE then
        ToldNonsense()
    else let
        val event = @{
            kind = kind,
            x = what,
            y = n,
            button = ReadNoButton(),
            mods = @{ctrl = false, shift = false, alt = false},
            key = 0,
            letter = 0
        }: WindowEvent
    in
        ToldEvent(event)
    end

fn system_told{w:pos | w <= TOLD_BACK}{n:int}(what: int(w), n: int(n)):<1> Told =
    event_with_text(KindSystem(), what, n)

(* ---- Keys ---- *)

(* The editing keys. *)
fn named_key{n:nat}(number: int(n)):<> KeyId =
    case+ number of
    | 19 => key_code(KeyUp())
    | 20 => key_code(KeyDown())
    | 21 => key_code(KeyLeft())
    | 22 => key_code(KeyRight())
    | 61 => key_code(KeyTab())
    | 62 => 32
    | 66 => key_code(KeyReturn())
    | 160 => key_code(KeyReturn())
    | 67 => key_code(KeyBackspace())
    | 92 => key_code(KeyPageUp())
    | 93 => key_code(KeyPageDown())
    | 111 => key_code(KeyEscape())
    | 112 => key_code(KeyDelete())
    | 122 => key_code(KeyHome())
    | 123 => key_code(KeyEnd())
    (* a key that only types something, as a letter of another script or a sign *)
    | _ => 0

(* The key of an Android key number: the letters and digits as ASCII, the editing keys by name; 0 for one the keymap has
   no name for. *)
fn key_of{n:nat}(number: int(n)):<> KeyId =
    if number - 29 < 26 then (
        if number >= 29 then
            number - 29 + 97
        else if number < 7 then
            0
        else if number <= 16 then
            number - 7 + 48
        else
            named_key(number)
    ) else if number < 131 then
        named_key(number)
    else if number <= 142 then
        number - 131 + 272
    else
        named_key(number)

(* The key by what it types where Android's number tells nothing: ASCII, letters small. *)
fn key_typing(c: Typed):<> KeyId =
    if c < 32 then
        0
    else if c > 126 then
        0
    else if c < 65 then
        c
    else if c <= 90 then
        c + 32
    else
        c

fn letter_of(key: KeyId):<> KeyCharRead =
    if key > 122 then
        0
    else if key >= 97 then
        key
    else if key > 57 then
        0
    else if key >= 48 then
        key
    else
        0

fn key_event_of(key: KeyId, held: Mods):<> WindowEvent =
    @{
        kind = KindKey(),
        x = 0,
        y = 0,
        button = ReadNoButton(),
        mods = held,
        key = key,
        letter = letter_of(key)
    }

(* A key's own control code (Enter types LF) is not text, and neither is half a pair of UTF-16. *)
fn typed_of{c:int}(c: int(c)):<> Typed =
    if c < 32 then
        0
    else if c >= 1114112 then
        0
    else if c < 55296 then
        (if c = 127 then 0 else c)
    else if c < 57344 then
        0
    else
        c

(* All but the last six bits of a character, and those as a byte behind the first one of UTF-8. *)
typedef SixBits(c:int) = [q:nat | 64 * q <= c; c < 64 * q + 64] @(int(q), ByteValue)

fn six_bits{c:nat | c < 1114112}(c: int(c)):<> SixBits(c) = let
    prval [q:int,r:int] pdm = divmod_istot{c,64}()
    prval () = divmod_mul_elim(pdm)
    prval pq = divmod_elim(pdm)
    prval () = mul_elim(pq)
    val above = arith_ndiv(c, 64)
in
    @(above, 128 + (c - 64 * above))
end

implement typed_text(text, c) =
    if c = 0 then
        0
    else if c < 128 then let
        val () = bufn_set(text, 0, c)
    in
        1
    end else let
        val @(c1, last) = six_bits(c)
    in
        if c < 2048 then let
            val () = bufn_set(text, 0, 192 + c1)
            val () = bufn_set(text, 1, last)
        in
            2
        end else let
            val @(c2, third) = six_bits(c1)
        in
            if c < 65536 then let
                val () = bufn_set(text, 0, 224 + c2)
                val () = bufn_set(text, 1, third)
                val () = bufn_set(text, 2, last)
            in
                3
            end else let
                val @(c3, second) = six_bits(c2)
                val () = bufn_set(text, 0, 240 + c3)
                val () = bufn_set(text, 1, second)
                val () = bufn_set(text, 2, third)
                val () = bufn_set(text, 3, last)
            in
                4
            end
        end
    end

(* Whether the bit is in the word, and the word without it. *)
fn bit_off{b:pos}{x:nat | x < 2 * b}(x: int(x), bit: int(b)):<> [v:nat | v < b] @(int(v), bool) =
    if x >= bit then @(x - bit, true) else @(x, false)

fn key_told{x,y:int}(x: int(x), y: int(y)):<1> Told =
    if x < 0 then
        ToldNonsense()
    else if x >= 2 * KEY_WITH_ALT then
        ToldNonsense()
    else let
        val @(below_alt, alt) = bit_off(x, KEY_WITH_ALT)
        val @(below_ctrl, ctrl) = bit_off(below_alt, KEY_WITH_CTRL)
        val @(number, shift) = bit_off(below_ctrl, KEY_SHIFTED)
        val typed = typed_of(y)
        val named = key_of(number)
        val key = (if named > 0 then named else key_typing(typed)): KeyId
    in
        ToldKey(key_event_of(key, @{ctrl = ctrl, shift = shift, alt = alt}), typed)
    end

(* A place past what a screen has is none, and so is the touch. *)
fn touched{x,y,at:int}(kind: TouchKind, x: int(x), y: int(y), at: int(at)):<1> Told =
    if x < ~PX_MAX_VALUE then
        ToldNonsense()
    else if x > PX_MAX_VALUE then
        ToldNonsense()
    else if y < ~PX_MAX_VALUE then
        ToldNonsense()
    else if y > PX_MAX_VALUE then
        ToldNonsense()
    else if at < 0 then
        ToldNonsense()
    else if at > 2147483647 then
        ToldNonsense()
    else
        ToldTouch(@{kind = kind, at = at, x = x, y = y})

implement told_of(message) = let
    val what = bufn_get32(message, 0)
    val x = bufn_get32(message, 1)
    val y = bufn_get32(message, 2)
    val last = bufn_get32(message, 3)
in
    if what = TOLD_SURFACE then
        surface_of(x, y, last)
    else if what = TOLD_SURFACE_GONE then
        ToldSurfaceGone()
    else if what = TOLD_MOVE then
        pointed(KindMotion(), ReadNoButton(), x, y)
    else if what = TOLD_DOWN then
        pointed(KindDown(), ReadLeft(), x, y)
    else if what = TOLD_UP then
        pointed(KindUp(), ReadLeft(), x, y)
    else if what = TOLD_WHEEL_UP then
        pointed(KindWheel(), ReadWheelUp(), x, y)
    else if what = TOLD_WHEEL_DOWN then
        pointed(KindWheel(), ReadWheelDown(), x, y)
    else if what = TOLD_CLOSE then
        ToldEvent(event_bare(KindClose()))
    else if what = TOLD_REST then
        system_told(what, 0)
    else if what = TOLD_FRONT then
        system_told(what, 0)
    else if what = TOLD_BACK then
        system_told(what, 0)
    else if what = TOLD_FOLDER then
        system_told(what, last)
    else if what = TOLD_EDIT then
        system_told(what, last)
    else if what = TOLD_KEY then
        key_told(x, y)
    else if what = TOLD_PASTE then
        event_with_text(KindSelNotify(), what, last)
    else if what = TOLD_TOUCH_DOWN then
        touched(TouchDown(), x, y, last)
    else if what = TOLD_TOUCH_MOVE then
        touched(TouchMove(), x, y, last)
    else if what = TOLD_TOUCH_UP then
        touched(TouchUp(), x, y, last)
    else if what = TOLD_TOUCH_TWO then
        touched(TouchTwo(), x, y, last)
    else if what = TOLD_TOUCH_LOST then
        touched(TouchLost(), x, y, last)
    else if what = TOLD_TOUCH_RULES then
        ToldRules(touch_rules_of(x, y))
    else
        ToldNonsense()
end

(* ---- News of the system ---- *)

fn gesture_code(kind: GestureKind):<> [c:nat | c <= 7] int(c) =
    case+ kind of
    | GestureNone() => 0
    | GestureTap() => 1
    | GestureHold() => 2
    | GesturePull() => 3
    | GesturePulled() => 4
    | GestureLeft() => 5
    | GestureWider() => 6
    | GestureCloser() => 7

fn gesture_kind{c:int}(code: int(c)):<> GestureKind =
    case+ code of
    | 1 => GestureTap()
    | 2 => GestureHold()
    | 3 => GesturePull()
    | 4 => GesturePulled()
    | 5 => GestureLeft()
    | 6 => GestureWider()
    | 7 => GestureCloser()
    | _ => GestureNone()

implement gesture_event(gesture) =
    @{
        kind = KindSystem(),
        x = gesture.x,
        y = gesture.y,
        button = ReadNoButton(),
        mods = @{ctrl = false, shift = false, alt = false},
        key = 0,
        letter = gesture_code(gesture.kind)
    }

fn px_of(v: PxRead):<> Px = if v < ~PX_MAX_VALUE then ~PX_MAX_VALUE else v

implement event_text_bytes(event) =
    if event.letter > 0 then
        0
    else if is_kind_ev(event.kind, KindSystem()) orelse is_kind_ev(event.kind, KindSelNotify())
    then let
        val n = event.y
    in
        if n > 0 then n else 0
    end else
        0

fn text_let_go(text: Option_vt(Buf)):<1> void =
    case+ text of
    | ~None_vt() => ()
    | ~Some_vt(b) => buf_free(b)

fn bare_news(what: PxRead):<1> SystemNews =
    if what = TOLD_REST then
        NewsRest()
    else if what = TOLD_FRONT then
        NewsFront()
    else if what = TOLD_BACK then
        NewsBack()
    else
        NewsNone()

(* One place of an edit. *)
fn edit_place{n:nat}{i:nat | 4 * i + 4 <= n}(
    b: !BufN(n),
    i: int(i)
):<> [v:int | ~1 <= v; v <= SZ_MAX] int(v) = let
    val v = bufn_get32(b, i)
in
    if v < 0 then
        ~1
    else if v > 1073741823 then
        ~1
    else
        v
end

(* The five numbers before the text, and the text without them. *)
fn edit_in{n:nat | EDIT_HEAD_BYTES <= n}{m:nat | EDIT_HEAD_BYTES <= m; m <= n; n <= SZ_MAX}(
    b: !BufN(n),
    m: int(m)
):<1> SystemNews = let
    val turn = edit_place(b, 0)
    val start = edit_place(b, 1)
    val finish = edit_place(b, 2)
    val anchor = edit_place(b, 3)
    val caret = edit_place(b, 4)
in
    if turn < 0 then
        NewsNone()
    else if start < 0 then
        NewsNone()
    else if finish < 0 then
        NewsNone()
    else if anchor < 0 then
        NewsNone()
    else if caret < 0 then
        NewsNone()
    else let
        var text = buf_make(m - EDIT_HEAD_BYTES + 1)
        val () = buf_append_range(text, b, EDIT_HEAD_BYTES, m - EDIT_HEAD_BYTES)
        val edit = @{
            turn = turn,
            start = start,
            finish = finish,
            anchor = anchor,
            caret = caret
        }: FieldEdit
    in
        NewsEdit(edit, text)
    end
end

(* An edit whose head is not whole, or has a number no place has, is none. *)
fn edit_whole{n:nat | n <= SZ_MAX}(b: !BufN(n)):<1> SystemNews = let
    val m = bufn_len(b)
in
    if m >= EDIT_HEAD_BYTES then
        edit_in(b, m)
    else
        NewsNone()
end

fn edit_news(whole: Buf):<1> SystemNews = let
    val b = buf_index_open(whole)
    val news = edit_whole(b)
    val () = bufn_free(b)
in
    news
end

implement news_of(event, text) =
    if event.letter > 0 then let
        val () = text_let_go(text)
    in
        NewsTouch(@{kind = gesture_kind(event.letter), x = px_of(event.x), y = px_of(event.y)})
    end else if event.x = TOLD_FOLDER then (
        case+ text of
        | ~Some_vt(path) => NewsFolder(path)
        | ~None_vt() => NewsNone()
    ) else if event.x = TOLD_EDIT then (
        case+ text of
        | ~Some_vt(whole) => edit_news(whole)
        | ~None_vt() => NewsNone()
    ) else let
        val () = text_let_go(text)
    in
        bare_news(event.x)
    end
