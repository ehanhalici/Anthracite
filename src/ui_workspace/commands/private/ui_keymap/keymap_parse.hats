(* The first byte of [i, en) that is not a blank, or en. *)
fun km_skip_ws{i,e:nat | i <= e; e <= SZ_MAX}(
    b: !Buf,
    i: int(i),
    en: int(e)
): [r:nat | i <= r; r <= e] int(r) = let
    val r = buf_skip_either(b, i, en, CHAR_SPACE, CHAR_TAB)
in
    if r >= 0 then r else en
end

(* The first blank of [i, en), or en. *)
fun km_find_ws{i,e:nat | i <= e; e <= SZ_MAX}(
    b: !Buf,
    i: int(i),
    en: int(e)
): [r:nat | i <= r; r <= e] int(r) = let
    val r = buf_find_either(b, i, en, CHAR_SPACE, CHAR_TAB)
in
    if r >= 0 then r else en
end

fun km_parse_key_name_a{lo,hi:nat | lo <= hi; hi <= SZ_MAX}(
    b: !Buf,
    st: int(lo),
    en: int(hi)
): KmKey =
    if km_slice_eq(b, st, en, "left") then
        KEYCODE_LEFT
    else if km_slice_eq(b, st, en, "right") then
        KEYCODE_RIGHT
    else if km_slice_eq(b, st, en, "up") then
        KEYCODE_UP
    else if km_slice_eq(b, st, en, "down") then
        KEYCODE_DOWN
    else if km_slice_eq(b, st, en, "backspace") then
        KEYCODE_BACKSPACE
    else if km_slice_eq(b, st, en, "delete") orelse km_slice_eq(b, st, en, "del") then
        KEYCODE_DELETE
    else if km_slice_eq(b, st, en, "home") then
        KEYCODE_HOME
    else if km_slice_eq(b, st, en, "end") then
        KEYCODE_END
    else if km_slice_eq(b, st, en, "return") orelse km_slice_eq(b, st, en, "enter") then
        KEYCODE_RETURN
    else if km_slice_eq(b, st, en, "tab") then
        KEYCODE_TAB
    else if km_slice_eq(b, st, en, "escape") orelse km_slice_eq(b, st, en, "esc") then
        KEYCODE_ESCAPE
    else if km_slice_eq(b, st, en, "pageup") orelse km_slice_eq(b, st, en, "page_up") then
        KEYCODE_PAGE_UP
    else if km_slice_eq(b, st, en, "pagedown") orelse km_slice_eq(b, st, en, "page_down") then
        KEYCODE_PAGE_DOWN
    else if km_slice_eq(b, st, en, "wheelup") orelse km_slice_eq(b, st, en, "wheel_up") then
        KEYCODE_WHEEL_UP
    else if km_slice_eq(b, st, en, "wheeldown") orelse km_slice_eq(b, st, en, "wheel_down") then
        KEYCODE_WHEEL_DOWN
    else if km_slice_eq(b, st, en, "space") then
        CHAR_SPACE
    else
        0

(* The key a chord ends with: one character, or a name; 0 when it is none. *)
fun km_parse_key_name{lo,hi:nat | lo <= hi; hi <= SZ_MAX}(
    b: !Buf,
    st: int(lo),
    en: int(hi)
): KmKey =
    if en - st = 1 then let
        val c = buf_peek(b, st)
    in
        if c < 0 then 0 else km_lower_byte(c)
    end else
        km_parse_key_name_a(b, st, en)

(* The modifier a word names. *)
datatype ModName =
    | ModCtrl
    | ModAlt
    | ModShift
    | ModNone

fun km_mod_name{lo,hi:nat | lo <= hi; hi <= SZ_MAX}(b: !Buf, st: int(lo), en: int(hi)): ModName =
    if km_slice_eq(b, st, en, "ctrl") orelse km_slice_eq(b, st, en, "c") then
        ModCtrl()
    else if km_slice_eq(b, st, en, "alt")
        orelse km_slice_eq(b, st, en, "m")
        orelse km_slice_eq(b, st, en, "meta")
    then
        ModAlt()
    else if km_slice_eq(b, st, en, "shift") orelse km_slice_eq(b, st, en, "s") then
        ModShift()
    else
        ModNone()

(* The modifiers a chord has named so far. *)
typedef ModSet = @{
    ctrl = Toggle,
    alt = Toggle,
    shift = Toggle
}

fun km_add_mod(set: ModSet, name: ModName): ModSet =
    case+ name of
    | ModCtrl() => @{ctrl = On(), alt = set.alt, shift = set.shift}
    | ModAlt() => @{ctrl = set.ctrl, alt = On(), shift = set.shift}
    | ModShift() => @{ctrl = set.ctrl, alt = set.alt, shift = On()}
    | ModNone() => set

(* The KEYMOD_* bits of the set, 0 to 7. *)
fun km_set_mods(set: ModSet): KmMods =
    if is_on(set.ctrl) then (
        if is_on(set.alt) then
            (if is_on(set.shift) then 7 else 3)
        else
            (if is_on(set.shift) then 5 else 1)
    ) else (
        if is_on(set.alt) then
            (if is_on(set.shift) then 6 else 2)
        else
            (if is_on(set.shift) then 4 else 0)
    )

(* A chord read: its key is 0 when the text is no chord. *)
typedef Chord = @{
    mods = KmMods,
    key = KmKey
}

fun km_no_chord(): Chord = @{mods = 0, key = 0}

(* Chord text: modifiers and a key joined with + or -. i <= en are static, every step
   consumes the separator found in [i, en): the metric en - i falls. *)
fun km_parse_chord_m{i,e:nat | i <= e; e <= SZ_MAX} .<e-i>. (
    b: !Buf,
    i: int(i),
    en: int(e),
    set: ModSet
): Chord =
    if i >= en then
        km_no_chord()
    else let
        val sep = buf_find_either(b, i, en, CHAR_PLUS, CHAR_MINUS)
    in
        if sep < 0 then
            @{mods = km_set_mods(set), key = km_parse_key_name(b, i, en)}
        else if sep = i then (
            if en - i = 1 then
                @{mods = km_set_mods(set), key = km_parse_key_name(b, i, en)}
            else
                km_no_chord()
        ) else (
            case+ km_mod_name(b, i, sep) of
            | ModCtrl() => km_parse_chord_m(b, sep + 1, en, km_add_mod(set, ModCtrl()))
            | ModAlt() => km_parse_chord_m(b, sep + 1, en, km_add_mod(set, ModAlt()))
            | ModShift() => km_parse_chord_m(b, sep + 1, en, km_add_mod(set, ModShift()))
            | ModNone() => km_no_chord()
        )
    end

fun km_parse_one_chord{lo,hi:nat | lo <= hi; hi <= SZ_MAX}(
    b: !Buf,
    st: int(lo),
    en: int(hi)
): Chord = km_parse_chord_m(b, st, en, @{ctrl = Off(), alt = Off(), shift = Off()})

fun km_seq_of_chords(c1: Chord, c2: Chord): KmSeq = keymap_seq(c1.mods, c1.key, c2.mods, c2.key)

(* The sequence of [st0, en0): one chord, or two split by blanks; a text that is no chord, or
   whose second chord is none, names no sequence. *)
fun km_parse_seq{s,e:nat | s <= e; e <= SZ_MAX}(
    src: !Buf,
    st0: int(s),
    en0: int(e)
): Option_vt(KmSeq) = let
    val st = km_skip_ws(src, st0, en0)
    val sp = km_find_ws(src, st, en0)
in
    if st >= en0 then
        None_vt()
    else if sp >= en0 then let
        val c1 = km_parse_one_chord(src, st, en0)
    in
        if c1.key > 0 then
            Some_vt(km_seq_of_chords(c1, km_no_chord()))
        else
            None_vt()
    end else let
        val st2 = km_skip_ws(src, sp, en0)
        val c1 = km_parse_one_chord(src, st, sp)
    in
        if c1.key > 0 then (
            if st2 >= en0 then
                Some_vt(km_seq_of_chords(c1, km_no_chord()))
            else let
                val c2 = km_parse_one_chord(src, st2, km_find_ws(src, st2, en0))
            in
                if c2.key > 0 then
                    Some_vt(km_seq_of_chords(c1, c2))
                else
                    None_vt()
            end
        ) else
            None_vt()
    end
end

(* The range a caller names is parsed once: a negative end, or a start outside [0, end], names
   no sequence. *)
implement keymap_parse_sequence(src, st0, en0) = let
    val e = km_nat(en0)
in
    if e >= 0 then let
        val s = km_start(e, st0)
    in
        if s >= 0 then
            km_parse_seq(src, s, e)
        else
            None_vt()
    end else
        None_vt()
end

fun km_append_extra_key(dst: &Buf >> _, key: KmKey): void =
    if key = KEYCODE_PAGE_DOWN then
        buffer_append_string(dst, "PageDown")
    else if key = KEYCODE_WHEEL_UP then
        buffer_append_string(dst, "WheelUp")
    else if key = KEYCODE_WHEEL_DOWN then
        buffer_append_string(dst, "WheelDown")
    else if key = CHAR_SPACE then
        buffer_append_string(dst, "Space")
    else if key >= CHAR_LOWER_A then (
        if key <= CHAR_LOWER_Z then
            buffer_push_byte(dst, key - 32)
        else
            km_append_printable(dst, key)
    ) else
        km_append_printable(dst, key)

(* A printable ASCII key is its own character. *)
and km_append_printable(dst: &Buf >> _, key: KmKey): void =
    if key >= 33 then (
        if key <= 126 then
            buffer_push_byte(dst, key)
        else
            buffer_preserve(dst)
    ) else
        buffer_preserve(dst)

fun km_append_key_name(dst: &Buf >> _, key: KmKey): void =
    if key = KEYCODE_LEFT then
        buffer_append_string(dst, "Left")
    else if key = KEYCODE_RIGHT then
        buffer_append_string(dst, "Right")
    else if key = KEYCODE_UP then
        buffer_append_string(dst, "Up")
    else if key = KEYCODE_DOWN then
        buffer_append_string(dst, "Down")
    else if key = KEYCODE_BACKSPACE then
        buffer_append_string(dst, "Backspace")
    else if key = KEYCODE_DELETE then
        buffer_append_string(dst, "Delete")
    else if key = KEYCODE_HOME then
        buffer_append_string(dst, "Home")
    else if key = KEYCODE_END then
        buffer_append_string(dst, "End")
    else if key = KEYCODE_RETURN then
        buffer_append_string(dst, "Return")
    else if key = KEYCODE_TAB then
        buffer_append_string(dst, "Tab")
    else if key = KEYCODE_ESCAPE then
        buffer_append_string(dst, "Escape")
    else if key = KEYCODE_PAGE_UP then
        buffer_append_string(dst, "PageUp")
    else
        km_append_extra_key(dst, key)

implement keymap_format_chord(mods, key, dst) = let
    val () =
        if anth_iand(mods, KEYMOD_CTRL) != 0 then
            buffer_append_string(dst, "Ctrl+")
        else
            ()
    val () =
        if anth_iand(mods, KEYMOD_ALT) != 0 then
            buffer_append_string(dst, "Alt+")
        else
            ()
    val () =
        if anth_iand(mods, KEYMOD_SHIFT) != 0 then
            buffer_append_string(dst, "Shift+")
        else
            ()
    val k = km_key(key)
in
    if k >= 0 then
        km_append_key_name(dst, k)
    else
        buffer_preserve(dst)
end
