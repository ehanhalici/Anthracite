(* The renderer's lookups in the frame's answer memo (ui_render.sats, "The frame's answer
   memo"). A lookup never reads and never waits: it finds the answer the shell gave, or
   records the request (an entry whose slot is SlotAsked, used) and says it is not known.
   The shell answers the requests in src/ui_workspace/application/render_effects.dats. *)
fn memo_kind_rank(kind: MemoKind):<> natLt(9) =
    case+ kind of
    | MemoStamp() => 0
    | MemoNote() => 1
    | MemoFile() => 2
    | MemoHead() => 3
    | MemoStat() => 4
    | MemoResolve() => 5
    | MemoInAttachments() => 6
    | MemoInAssets() => 7
    | MemoInImages() => 8

fn memo_kind_same(a: MemoKind, b: MemoKind):<> bool = memo_kind_rank(a) = memo_kind_rank(b)

implement memo_key_free(key) =
    case+ key of
    | ~MemoKey(kind, a, b) => let
            val () = buf_free(a)
        in
            buf_free(b)
        end

fn memo_path_free(found: Option_vt(Buf)):<1> void =
    case+ found of
    | ~Some_vt(b) => buf_free(b)
    | ~None_vt() => ()

implement memo_slot_free(slot) =
    case+ slot of
    | ~SlotAsked() => ()
    | ~SlotFlat(stamp) => ()
    | ~SlotPath(found, _) => memo_path_free(found)
    | ~SlotNote(note) => note_read_free(note)
    | ~SlotFile(file) => file_read_free(file)

fun memo_free_walk{n:nat} .<n>. (m: MemoList(n)):<1> void =
    case+ m of
    | ~MemoNil() => ()
    | ~MemoCons(key, slot, used, rest) => let
            val () = memo_key_free(key)
            val () = memo_slot_free(slot)
        in
            memo_free_walk(rest)
        end

implement memo_free(m) = memo_free_walk(m)

implement memo_bounded(m) =
    case+ m of
    | MemoNil() => ()
    | MemoCons(_, _, _, _) => ()

(* The count is at most MEMO_MAX (the bound of MemoCons), so it is counted up in strict
   arithmetic: acc + n stays the count of the whole memo. *)
fun memo_count_walk{n,a:nat | n + a <= MEMO_MAX} .<n>. (
    m: !MemoList(n),
    acc: int(a)
):<> int(n + a) =
    case+ m of
    | MemoNil() => acc
    | MemoCons(_, _, _, rest) => memo_count_walk(rest, acc + 1)

implement memo_count(m) = let
    val () = memo_bounded(m)
in
    memo_count_walk(m, 0)
end

(* The shell and the lookups take the memo out of the cache and put it back: the cache holds
   no memo meanwhile. *)
implement cache_memo_take(cache) = let
    val taken = cache.memo
    val () = cache.memo := MemoNil()
in
    taken
end

fn memo_is_empty{n:nat}(m: !MemoList(n)):<> bool =
    case+ m of
    | MemoNil() => true
    | MemoCons(key, slot, used, rest) => false

(* An empty memo is not kept: a cache that asked nothing has no memo cell. *)
implement cache_memo_put(cache, m) =
    if memo_is_empty(m) then
        memo_free(m)
    else let
        val old = cache.memo
        val () = cache.memo := m
    in
        memo_free(old)
    end

typedef MemoHit = @{
    present = bool,
    known = bool,
    stamp = SourceStamp
}

fn memo_hit(present: bool, known: bool, stamp: SourceStamp):<> MemoHit =
    @{present = present, known = known, stamp = stamp}

(* The stamp a found path slot carries: exists says the path is some. *)
fn memo_some_stamp(some: bool):<> SourceStamp =
    @{
        exists = some,
        seconds = 0LL,
        nanoseconds = 0,
        length = 0LL,
        device = 0ULL,
        inode = 0ULL,
        shadow = false
    }

fn memo_key_is(key: !MemoKey, kind: MemoKind, a: !Buf, b: !Buf):<1> bool =
    case+ key of
    | MemoKey(k, ka, kb) =>
        memo_kind_same(k, kind)
            andalso buffer_equal_from(ka, a, 0)
            andalso buffer_equal_from(kb, b, 0)

fn memo_key_is_path(key: !MemoKey, kind: MemoKind, a: !Buf):<1> bool =
    case+ key of
    | MemoKey(k, ka, kb) => memo_kind_same(k, kind) andalso buffer_equal_from(ka, a, 0)

(* What a slot answers: a known stamp (flat), a known path (appended to dst) or nothing yet. *)
fn memo_slot_hit(slot: !MemoSlot, dst: &Buf >> Buf):<1> MemoHit =
    case+ slot of
    | SlotAsked() => memo_hit(true, false, embedded_source_absent())
    | SlotFlat(stamp) => memo_hit(true, true, stamp)
    | SlotPath(found, _) => (
            case+ found of
            | Some_vt(b) => let
                    val () = buffer_append_all(dst, b)
                in
                    memo_hit(true, true, memo_some_stamp(true))
                end
            | None_vt() => memo_hit(true, true, memo_some_stamp(false))
        )
    | SlotNote(note) => memo_hit(true, false, embedded_source_absent())
    | SlotFile(file) => memo_hit(true, false, embedded_source_absent())

(* The same for a lookup that wants no path: a known path reads as exists. *)
fn memo_slot_flat(slot: !MemoSlot):<> MemoHit =
    case+ slot of
    | SlotAsked() => memo_hit(true, false, embedded_source_absent())
    | SlotFlat(stamp) => memo_hit(true, true, stamp)
    | SlotPath(found, _) => (
            case+ found of
            | Some_vt(b) => memo_hit(true, true, memo_some_stamp(true))
            | None_vt() => memo_hit(true, true, memo_some_stamp(false))
        )
    | SlotNote(note) => memo_hit(true, false, embedded_source_absent())
    | SlotFile(file) => memo_hit(true, false, embedded_source_absent())

fn memo_slot_taken(slot: !MemoSlot):<> bool =
    case+ slot of
    | SlotNote(note) => true
    | SlotFile(file) => true
    | SlotAsked() => false
    | SlotFlat(stamp) => false
    | SlotPath(found, _) => false

(* The entry of (kind, a, b), marked used. *)
fun memo_find{n:nat} .<n>. (
    m: !MemoList(n),
    kind: MemoKind,
    a: !Buf,
    b: !Buf,
    dst: &Buf >> Buf
):<1> MemoHit =
    case+ m of
    | MemoNil() => memo_hit(false, false, embedded_source_absent())
    | @MemoCons(key, slot, used, rest) =>
        if memo_key_is(key, kind, a, b) then let
            val () = used := true
            val hit = memo_slot_hit(slot, dst)
            prval () = fold@(m)
        in
            hit
        end else let
            val hit = memo_find(rest, kind, a, b, dst)
            prval () = fold@(m)
        in
            hit
        end

fun memo_find_path{n:nat} .<n>. (m: !MemoList(n), kind: MemoKind, a: !Buf):<1> MemoHit =
    case+ m of
    | MemoNil() => memo_hit(false, false, embedded_source_absent())
    | @MemoCons(key, slot, used, rest) =>
        if memo_key_is_path(key, kind, a) then let
            val () = used := true
            val hit = memo_slot_flat(slot)
            prval () = fold@(m)
        in
            hit
        end else let
            val hit = memo_find_path(rest, kind, a)
            prval () = fold@(m)
        in
            hit
        end

(* A full memo makes no request: the lookup reads as absent. *)
fn memo_ask{n:nat}(m: &MemoList(n) >> Memo, kind: MemoKind, a: !Buf, b: !Buf):<1> void =
    if memo_count(m) < MEMO_MAX then
        m := MemoCons(MemoKey(kind, buffer_clone(a), buffer_clone(b)), SlotAsked(), true, m)
    else
        ()

fn memo_ask_path{n:nat}(m: &MemoList(n) >> Memo, kind: MemoKind, a: !Buf):<1> void =
    if memo_count(m) < MEMO_MAX then
        m := MemoCons(MemoKey(kind, buffer_clone(a), buf_make(0)), SlotAsked(), true, m)
    else
        ()

(* Unlinks the answered note or file of (kind, a) in place and returns its slot. *)
fun memo_take_at{n:nat} .<n>. (
    m: &MemoList(n) >> [k:nat | k <= n] MemoList(k),
    kind: MemoKind,
    a: !Buf
):<1> Option_vt(MemoSlot) =
    case+ m of
    | MemoNil() => None_vt()
    | @MemoCons{k}(key, slot, used, rest) =>
        if memo_key_is_path(key, kind, a) andalso memo_slot_taken(slot) then let
            val tail = rest
            val old_key = key
            val old_slot = slot
            val () = free@{k}{0}(m)
            val () = m := tail
            val () = memo_key_free(old_key)
        in
            Some_vt(old_slot)
        end else let
            val r = memo_take_at(rest, kind, a)
            prval () = fold@(m)
        in
            r
        end

fun memo_asked_any{n:nat} .<n>. (m: !MemoList(n)):<> bool =
    case+ m of
    | MemoNil() => false
    | MemoCons(key, slot, used, rest) =>
        case+ slot of
        | SlotAsked() => true
        | SlotFlat(stamp) => memo_asked_any(rest)
        | SlotPath(found, _) => memo_asked_any(rest)
        | SlotNote(note) => memo_asked_any(rest)
        | SlotFile(file) => memo_asked_any(rest)

implement cache_memo_unanswered(cache) = memo_asked_any(cache.memo)

(* ---- The lookups ---- *)
(* The stamp of the note source at path (as the shell answered it); a request not yet
   answered reads as absent. *)
fn memo_stamp_state(c: &Cache >> _, path: !Buf):<1> @(bool, EmbedSourceStamp) = let
    var m: Memo = cache_memo_take(c)
    val hit = memo_find_path(m, MemoStamp(), path)
    val () =
        if hit.present then
            ()
        else
            memo_ask_path(m, MemoStamp(), path)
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

fn memo_stamp(c: &Cache >> _, path: !Buf):<1> EmbedSourceStamp = let
    val @(known, stamp) = memo_stamp_state(c, path)
in
    stamp
end

datatype MemoBool =
      MemoUnknown
    | MemoYes
    | MemoNo

fn memo_flag(c: &Cache >> _, kind: MemoKind, path: !Buf):<1> MemoBool = let
    var m: Memo = cache_memo_take(c)
    val hit = memo_find_path(m, kind, path)
    val () =
        if hit.present then
            ()
        else
            memo_ask_path(m, kind, path)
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
fn memo_stat(c: &Cache >> _, path: !Buf):<1> MemoBool = memo_flag(c, MemoStat(), path)

(* Whether the first bytes of the file at path are those of an image. *)
fn memo_sniff(c: &Cache >> _, path: !Buf):<1> MemoBool = memo_flag(c, MemoHead(), path)

(* What the memo tells of a link: nothing yet (the request is made), its path, or that a cut search
   found nothing. *)
datatype MemoLink =
      MemoLinkAsked
    | MemoLinkTold
    | MemoLinkUntold

(* The vault link rel resolved (os vault_resolve, by the shell), appended to dst when it is told. *)
fn memo_resolve(c: &Cache >> _, vault: !Buf, rel: !Buf, dst: &Buf >> Buf):<1> MemoLink = let
    var m: Memo = cache_memo_take(c)
    val hit = memo_find(m, MemoResolve(), vault, rel, dst)
    val () =
        if hit.present then
            ()
        else
            memo_ask(m, MemoResolve(), vault, rel)
    val () = cache_memo_put(c, m)
in
    if not(hit.known) then
        MemoLinkAsked()
    else if hit.stamp.exists then
        MemoLinkTold()
    else
        MemoLinkUntold()
end

(* vault/<folder> + rel when that file exists: Yes with the path appended to dst, No, or Unknown. *)
fn memo_media(
    c: &Cache >> _,
    vault: !Buf,
    folder: MediaFolder,
    rel: !Buf,
    dst: &Buf >> Buf
):<1> MemoBool = let
    var m: Memo = cache_memo_take(c)
    val hit = memo_find(m, folder, vault, rel, dst)
    val () =
        if hit.present then
            ()
        else
            memo_ask(m, folder, vault, rel)
    val () = cache_memo_put(c, m)
in
    if not(hit.known) then
        MemoUnknown()
    else if hit.stamp.exists then
        MemoYes()
    else
        MemoNo()
end

fn memo_ask_if_absent(m: &Memo >> _, kind: MemoKind, path: !Buf):<1> void = let
    val hit = memo_find_path(m, kind, path)
in
    if hit.present then
        ()
    else
        memo_ask_path(m, kind, path)
end

fn memo_slot_note(s: MemoSlot):<1> Option_vt(NoteRead) =
    case+ s of
    | ~SlotNote(n) => Some_vt(n)
    | ~SlotAsked() => None_vt()
    | ~SlotFlat(stamp) => None_vt()
    | ~SlotPath(found, _) => let
            val () = memo_path_free(found)
        in
            None_vt()
        end
    | ~SlotFile(file) => let
            val () = file_read_free(file)
        in
            None_vt()
        end

fn memo_slot_file(s: MemoSlot):<1> Option_vt(FileRead) =
    case+ s of
    | ~SlotFile(f) => Some_vt(f)
    | ~SlotAsked() => None_vt()
    | ~SlotFlat(stamp) => None_vt()
    | ~SlotPath(found, _) => let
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
fn memo_take_note(c: &Cache >> _, path: !Buf):<1> Option_vt(NoteRead) = let
    var m: Memo = cache_memo_take(c)
    val note = (
        case+ memo_take_at(m, MemoNote(), path) of
        | ~None_vt() => let
                val () = memo_ask_if_absent(m, MemoNote(), path)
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
fn memo_note_pending(c: &Cache >> _, path: !Buf):<1> bool = let
    var m: Memo = cache_memo_take(c)
    val hit = memo_find_path(m, MemoNote(), path)
    val () = cache_memo_put(c, m)
in
    hit.present andalso not(hit.known)
end

(* The request for the file at path, made when there is none. *)
fn memo_ask_file(c: &Cache >> _, path: !Buf):<1> void = let
    var m: Memo = cache_memo_take(c)
    val () = memo_ask_if_absent(m, MemoFile(), path)
in
    cache_memo_put(c, m)
end

(* The answered file at path (taken). *)
fn memo_take_file(c: &Cache >> _, path: !Buf):<1> Option_vt(FileRead) = let
    var m: Memo = cache_memo_take(c)
    val file = (
        case+ memo_take_at(m, MemoFile(), path) of
        | ~None_vt() => let
                val () = memo_ask_if_absent(m, MemoFile(), path)
            in
                None_vt()
            end
        | ~Some_vt(s) => memo_slot_file(s)
    ): Option_vt(FileRead)
    val () = cache_memo_put(c, m)
in
    file
end
