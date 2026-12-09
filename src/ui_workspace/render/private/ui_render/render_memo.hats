(* The renderer's lookups in the frame's answer memo (ui_render.sats, "The frame's answer
   memo"). A lookup never reads and never waits: it finds the answer the shell gave, or
   records the request (an entry whose slot is SlotAsked, used) and says it is not known.
   The shell answers the requests in src/ui_workspace/application/render_effects.dats. *)
implement memo_media_sub(index) =
    if ieq(index, 0) then
        "attachments/"
    else if ieq(index, 1) then
        "assets/"
    else
        "images/"

implement memo_key_free(key) =
    case+ key of
    | ~MemoKey(kind, a, b, arg) => let
            val () = buf_free(a)
        in
            buf_free(b)
        end

fun memo_path_free(found: Option_vt(Buf)): void =
    case+ found of
    | ~Some_vt(b) => buf_free(b)
    | ~None_vt() => ()

implement memo_slot_free(slot) =
    case+ slot of
    | ~SlotAsked() => ()
    | ~SlotFlat(stamp) => ()
    | ~SlotPath(found) => memo_path_free(found)
    | ~SlotNote(note) => note_read_free(note)
    | ~SlotFile(file) => file_read_free(file)

fun memo_free_walk{n:nat} .<n>. (m: MemoList(n)): void =
    case+ m of
    | ~MemoNil() => ()
    | ~MemoCons(key, slot, used, rest) => let
            val () = memo_key_free(key)
            val () = memo_slot_free(slot)
        in
            memo_free_walk(rest)
        end

implement memo_free(m) = memo_free_walk(m)

(* The memo is its own cell of the cache; the shell and the lookups take it out and put it
   back at the head, so it is found at once. *)
fun memo_cell_take{n:nat} .<n>. (cache: &CacheList(n) >> [m:nat] CacheList(m)): Option_vt(Memo) =
    case+ cache of
    | CNil() => None_vt()
    | @CMemo{k}(memo, rest) => let
            val tail = rest
            val taken = memo
            val () = free@{k}{0}(cache)
            val () = cache := tail
        in
            Some_vt(taken)
        end
    | @CWork(_, _, rest) => let
            val r = memo_cell_take(rest)
            prval () = fold@(cache)
        in
            r
        end
    | @CCons(_, _, _, _, rest) => let
            val r = memo_cell_take(rest)
            prval () = fold@(cache)
        in
            r
        end
    | @CEmbed(_, _, _, _, _, rest) => let
            val r = memo_cell_take(rest)
            prval () = fold@(cache)
        in
            r
        end
    | @CSelection(_, _, rest) => let
            val r = memo_cell_take(rest)
            prval () = fold@(cache)
        in
            r
        end
    | @CView(_, _, _, rest) => let
            val r = memo_cell_take(rest)
            prval () = fold@(cache)
        in
            r
        end

implement cache_memo_take(cache) =
    case+ memo_cell_take(cache) of
    | ~Some_vt(m) => m
    | ~None_vt() => MemoNil()

fun memo_is_empty{n:nat}(m: !MemoList(n)): bool =
    case+ m of
    | MemoNil() => true
    | MemoCons(key, slot, used, rest) => false

(* An empty memo is not kept: a cache that asked nothing has no memo cell. *)
implement cache_memo_put(cache, m) =
    if memo_is_empty(m) then
        memo_free(m)
    else
        cache := CMemo(m, cache)

typedef MemoHit = @{
    present = bool,
    known = bool,
    stamp = SourceStamp
}

fun memo_hit(present: bool, known: bool, stamp: SourceStamp): MemoHit =
    @{present = present, known = known, stamp = stamp}

(* The stamp a found path slot carries: exists says the path is some. *)
fun memo_some_stamp(some: bool): SourceStamp =
    @{
        exists = some,
        seconds = 0L,
        nanoseconds = 0,
        length = 0L,
        device = 0ULL,
        inode = 0ULL,
        shadow = false
    }

fun memo_key_is(key: !MemoKey, kind: int, a: !Buf, b: !Buf, arg: int): bool =
    case+ key of
    | MemoKey(k, ka, kb, karg) =>
        ieq(k, kind)
            andalso ieq(karg, arg)
            andalso buffer_equal_from(ka, a, 0)
            andalso buffer_equal_from(kb, b, 0)

fun memo_key_is_path(key: !MemoKey, kind: int, a: !Buf, arg: int): bool =
    case+ key of
    | MemoKey(k, ka, kb, karg) =>
        ieq(k, kind) andalso ieq(karg, arg) andalso buffer_equal_from(ka, a, 0)

(* What a slot answers: a known stamp (flat), a known path (appended to dst) or nothing yet. *)
fun memo_slot_hit(slot: !MemoSlot, dst: &Buf >> Buf): MemoHit =
    case+ slot of
    | SlotAsked() => memo_hit(true, false, embedded_source_absent())
    | SlotFlat(stamp) => memo_hit(true, true, stamp)
    | SlotPath(found) => (
            case+ found of
            | Some_vt(b) => let
                    val () = buffer_append_range(dst, b, 0, buf_len(b))
                in
                    memo_hit(true, true, memo_some_stamp(true))
                end
            | None_vt() => memo_hit(true, true, memo_some_stamp(false))
        )
    | SlotNote(note) => memo_hit(true, false, embedded_source_absent())
    | SlotFile(file) => memo_hit(true, false, embedded_source_absent())

(* The same for a lookup that wants no path: a known path reads as exists. *)
fun memo_slot_flat(slot: !MemoSlot): MemoHit =
    case+ slot of
    | SlotAsked() => memo_hit(true, false, embedded_source_absent())
    | SlotFlat(stamp) => memo_hit(true, true, stamp)
    | SlotPath(found) => (
            case+ found of
            | Some_vt(b) => memo_hit(true, true, memo_some_stamp(true))
            | None_vt() => memo_hit(true, true, memo_some_stamp(false))
        )
    | SlotNote(note) => memo_hit(true, false, embedded_source_absent())
    | SlotFile(file) => memo_hit(true, false, embedded_source_absent())

fun memo_slot_taken(slot: !MemoSlot): bool =
    case+ slot of
    | SlotNote(note) => true
    | SlotFile(file) => true
    | SlotAsked() => false
    | SlotFlat(stamp) => false
    | SlotPath(found) => false

(* The entry of (kind, a, b, arg), marked used. *)
fun memo_find{n:nat} .<n>. (
    m: !MemoList(n),
    kind: int,
    a: !Buf,
    b: !Buf,
    arg: int,
    dst: &Buf >> Buf
): MemoHit =
    case+ m of
    | MemoNil() => memo_hit(false, false, embedded_source_absent())
    | @MemoCons(key, slot, used, rest) =>
        if memo_key_is(key, kind, a, b, arg) then let
            val () = used := true
            val hit = memo_slot_hit(slot, dst)
            prval () = fold@(m)
        in
            hit
        end else let
            val hit = memo_find(rest, kind, a, b, arg, dst)
            prval () = fold@(m)
        in
            hit
        end

fun memo_find_path{n:nat} .<n>. (m: !MemoList(n), kind: int, a: !Buf, arg: int): MemoHit =
    case+ m of
    | MemoNil() => memo_hit(false, false, embedded_source_absent())
    | @MemoCons(key, slot, used, rest) =>
        if memo_key_is_path(key, kind, a, arg) then let
            val () = used := true
            val hit = memo_slot_flat(slot)
            prval () = fold@(m)
        in
            hit
        end else let
            val hit = memo_find_path(rest, kind, a, arg)
            prval () = fold@(m)
        in
            hit
        end

fun memo_ask(m: &Memo >> _, kind: int, a: !Buf, b: !Buf, arg: int): void =
    m := MemoCons(MemoKey(kind, buffer_clone(a), buffer_clone(b), arg), SlotAsked(), true, m)

fun memo_ask_path(m: &Memo >> _, kind: int, a: !Buf, arg: int): void =
    m := MemoCons(MemoKey(kind, buffer_clone(a), buf_make(0), arg), SlotAsked(), true, m)

(* Unlinks the answered note or file of (kind, a, arg) in place and returns its slot. *)
fun memo_take_at{n:nat} .<n>. (
    m: &MemoList(n) >> [k:nat] MemoList(k),
    kind: int,
    a: !Buf,
    arg: int
): Option_vt(MemoSlot) =
    case+ m of
    | MemoNil() => None_vt()
    | @MemoCons{k}(key, slot, used, rest) =>
        if memo_key_is_path(key, kind, a, arg) andalso memo_slot_taken(slot) then let
            val tail = rest
            val old_key = key
            val old_slot = slot
            val () = free@{k}{0}(m)
            val () = m := tail
            val () = memo_key_free(old_key)
        in
            Some_vt(old_slot)
        end else let
            val r = memo_take_at(rest, kind, a, arg)
            prval () = fold@(m)
        in
            r
        end

fun memo_asked_any{n:nat} .<n>. (m: !MemoList(n)): bool =
    case+ m of
    | MemoNil() => false
    | MemoCons(key, slot, used, rest) => (
            case+ slot of
            | SlotAsked() => true
            | SlotFlat(stamp) => memo_asked_any(rest)
            | SlotPath(found) => memo_asked_any(rest)
            | SlotNote(note) => memo_asked_any(rest)
            | SlotFile(file) => memo_asked_any(rest)
        )

fun memo_cell_asked{n:nat} .<n>. (cache: !CacheList(n)): bool =
    case+ cache of
    | CNil() => false
    | CMemo(m, rest) => memo_asked_any(m)
    | CWork(_, _, rest) => memo_cell_asked(rest)
    | CCons(_, _, _, _, rest) => memo_cell_asked(rest)
    | CEmbed(_, _, _, _, _, rest) => memo_cell_asked(rest)
    | CSelection(_, _, rest) => memo_cell_asked(rest)
    | CView(_, _, _, rest) => memo_cell_asked(rest)

implement cache_memo_unanswered(cache) = memo_cell_asked(cache)

(* ---- The lookups ---- *)
(* The stamp of the note source at path (as the shell answered it); a request not yet
   answered reads as absent. *)
fun memo_stamp_state(c: &Cache >> _, path: !Buf): @(bool, EmbedSourceStamp) = let
    var m: Memo = cache_memo_take(c)
    val hit = memo_find_path(m, MEMO_STAMP, path, 0)
    val () =
        if hit.present then
            ()
        else
            memo_ask_path(m, MEMO_STAMP, path, 0)
    val () = cache_memo_put(c, m)
in
    @(
        hit.known,
        if hit.known then
            hit.stamp
        else
            embedded_source_absent()
    )
end

fun memo_stamp(c: &Cache >> _, path: !Buf): EmbedSourceStamp = let
    val @(known, stamp) = memo_stamp_state(c, path)
in
    stamp
end

(* The stamp of path, or the absent one when there is no path to ask for. *)
(* The stamp of a resolved path; an empty path (a resolution still asked) names no source. *)
fun memo_stamp_named(c: &Cache >> _, path: !Buf): EmbedSourceStamp =
    if igt(buf_len(path), 0) then
        memo_stamp(c, path)
    else
        embedded_source_absent()

datatype MemoBool =
      MemoUnknown
    | MemoYes
    | MemoNo

fun memo_flag(c: &Cache >> _, kind: int, path: !Buf, arg: int): MemoBool = let
    var m: Memo = cache_memo_take(c)
    val hit = memo_find_path(m, kind, path, arg)
    val () =
        if hit.present then
            ()
        else
            memo_ask_path(m, kind, path, arg)
    val () = cache_memo_put(c, m)
in
    if not(hit.known) then
        MemoUnknown()
    else if hit.stamp.exists then
        MemoYes()
    else
        MemoNo()
end

(* Whether something is at path. *)
fun memo_stat(c: &Cache >> _, path: !Buf): MemoBool = memo_flag(c, MEMO_STAT, path, 0)

(* Whether the first bytes of the file at path are those of an image. *)
fun memo_sniff(c: &Cache >> _, path: !Buf): MemoBool = memo_flag(c, MEMO_HEAD, path, 4)

(* The vault link rel resolved (os vault_resolve, by the shell), appended to dst; false until answered. *)
fun memo_resolve(c: &Cache >> _, vault: !Buf, rel: !Buf, dst: &Buf >> Buf): bool = let
    var m: Memo = cache_memo_take(c)
    val hit = memo_find(m, MEMO_RESOLVE, vault, rel, 0, dst)
    val () =
        if hit.present then
            ()
        else
            memo_ask(m, MEMO_RESOLVE, vault, rel, 0)
    val () = cache_memo_put(c, m)
in
    hit.known
end

(* vault/<folder index> + rel when that file exists: Yes with the path appended to dst, No, or Unknown. *)
fun memo_media(c: &Cache >> _, vault: !Buf, index: int, rel: !Buf, dst: &Buf >> Buf): MemoBool = let
    var m: Memo = cache_memo_take(c)
    val hit = memo_find(m, MEMO_MEDIA, vault, rel, index, dst)
    val () =
        if hit.present then
            ()
        else
            memo_ask(m, MEMO_MEDIA, vault, rel, index)
    val () = cache_memo_put(c, m)
in
    if not(hit.known) then
        MemoUnknown()
    else if hit.stamp.exists then
        MemoYes()
    else
        MemoNo()
end

fun memo_ask_if_absent(m: &Memo >> _, kind: int, path: !Buf, arg: int): void = let
    val hit = memo_find_path(m, kind, path, arg)
in
    if hit.present then
        ()
    else
        memo_ask_path(m, kind, path, arg)
end

fun memo_slot_note(s: MemoSlot): Option_vt(NoteRead) =
    case+ s of
    | ~SlotNote(n) => Some_vt(n)
    | ~SlotAsked() => None_vt()
    | ~SlotFlat(stamp) => None_vt()
    | ~SlotPath(found) => let
            val () = memo_path_free(found)
        in
            None_vt()
        end
    | ~SlotFile(file) => let
            val () = file_read_free(file)
        in
            None_vt()
        end

fun memo_slot_file(s: MemoSlot): Option_vt(FileRead) =
    case+ s of
    | ~SlotFile(f) => Some_vt(f)
    | ~SlotAsked() => None_vt()
    | ~SlotFlat(stamp) => None_vt()
    | ~SlotPath(found) => let
            val () = memo_path_free(found)
        in
            None_vt()
        end
    | ~SlotNote(n) => let
            val () = note_read_free(n)
        in
            None_vt()
        end

(* The answered embedded note (taken: the entry is gone); its request is made when there is none. *)
fun memo_take_note(c: &Cache >> _, path: !Buf): Option_vt(NoteRead) = let
    var m: Memo = cache_memo_take(c)
    val note = (
        case+ memo_take_at(m, MEMO_NOTE, path, 0) of
        | ~None_vt() => let
                val () = memo_ask_if_absent(m, MEMO_NOTE, path, 0)
            in
                None_vt()
            end
        | ~Some_vt(s) => memo_slot_note(s)
    ): Option_vt(NoteRead)
    val () = cache_memo_put(c, m)
in
    note
end

(* The note of path is a request nothing has answered yet. *)
fun memo_note_pending(c: &Cache >> _, path: !Buf): bool = let
    var m: Memo = cache_memo_take(c)
    val hit = memo_find_path(m, MEMO_NOTE, path, 0)
    val () = cache_memo_put(c, m)
in
    hit.present andalso not(hit.known)
end

(* The answered file at path of at most limit bytes (taken). *)
fun memo_take_file(c: &Cache >> _, path: !Buf, limit: int): Option_vt(FileRead) = let
    var m: Memo = cache_memo_take(c)
    val file = (
        case+ memo_take_at(m, MEMO_FILE, path, limit) of
        | ~None_vt() => let
                val () = memo_ask_if_absent(m, MEMO_FILE, path, limit)
            in
                None_vt()
            end
        | ~Some_vt(s) => memo_slot_file(s)
    ): Option_vt(FileRead)
    val () = cache_memo_put(c, m)
in
    file
end
