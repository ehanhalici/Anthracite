#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "os/answers.sats"
staload "os/process.sats"
staload "os_win/handle.sats"
staload "os_win/wide.sats"
staload "os_win/files_c.sats"
staload "os_win/files_io.sats"
staload "os_win/files_path.sats"
staload "os_win/files_time.sats"
#include "foundation/checked_ix.hats"

(* ---- Failures --------------------------------------------------------------------------- *)

implement win_fault(error) =
    if error = ERROR_FILE_NOT_FOUND then
        FaultNothing()
    else if error = ERROR_PATH_NOT_FOUND then
        FaultNothing()
    else if error = ERROR_INVALID_NAME then
        FaultNoName()
    else if error = ERROR_BAD_PATHNAME then
        FaultNoName()
    else if error = ERROR_DIRECTORY then
        FaultNothing()
    else if error = ERROR_SHARING_VIOLATION then
        FaultHeld()
    else if error = ERROR_LOCK_VIOLATION then
        FaultHeld()
    else if error = ERROR_ACCESS_DENIED then
        FaultRefused()
    else if error = ERROR_INVALID_PARAMETER then
        FaultUnknown()
    else if error = ERROR_INVALID_FUNCTION then
        FaultUnknown()
    else if error = ERROR_NOT_SUPPORTED then
        FaultUnknown()
    else
        FaultOther()

(* An int of a call as the end of an effect: 0 is a failure, everything else none. *)
fn nonzero_is_done{r:int}(answer: int(r)):<> Effected =
    if answer = 0 then
        EffectFailed(IngressIoFailed())
    else
        EffectDone()

(* ---- Paths ------------------------------------------------------------------------------ *)

(* The text a call wrote into units: u of them, and what they say in UTF-8; none when they say nothing or
   half a character. *)
fn text_told{m:nat | m <= SZ_MAX}(units: BufN(m), u: uint):<1> Buf = let
    var text: Buf = buf_make(1)
    val u = int_word(g0uint2int_uint_int(u))
    val whole = bufn_capacity(units) / 2
    val () =
        if u > 0 then
            if u < whole then let
                val exact = text_of_wide(units, u, text)
            in
                if exact then () else buf_clear(text)
            end
    val () = bufn_free(units)
in
    text
end

(* The most units a path has on Windows, the one of 0 among them. *)
macdef PATH_UNITS_MAX = 32768

(* The whole path from its drive or server on; empty when the system does not tell one. *)
fn full_text(path: !Wide):<1> Buf = let
    val units = bufn_make(2 * PATH_UNITS_MAX)
    val u = os_full_path(wide_ptr(path), i2u(PATH_UNITS_MAX), bufn_ptr(units), the_null_ptr)
in
    text_told(units, u)
end

(* A path that does not say where it starts, or a long one. *)
fn wide_resolved(path: Wide):<1> WideRead = let
    val full = full_text(path)
in
    if buf_len(full) = 0 then let
        val () = wide_free(path)
        val () = buf_free(full)
    in
        WideRefused()
    end else let
        val () = wide_free(path)
        val unlimited = path_without_limit(full)
        val read = wide_of(unlimited)
        val () = buf_free(unlimited)
        val () = buf_free(full)
    in
        read
    end
end

fn wide_sound(path: !Buf):<1> WideRead = let
    val spelled = path_spelled(path)
    val read = wide_of(spelled)
    val () = buf_free(spelled)
in
    case+ read of
    | ~WideRefused() => WideRefused()
    | ~WideReady(w) =>
        if wide_units(w) >= PATH_UNITS_LONG then
            wide_resolved(w)
        else if path_is_whole(path) then
            WideReady(w)
        else
            wide_resolved(w)
end

implement wide_path(path) = let
    var text: Buf = buf_make(cstr_len(path))
    val () = buf_push_cstr(text, path)
    val read = (
        if path_is_sound(text) then
            wide_sound(text)
        else
            WideRefused()
    ): WideRead
    val () = buf_free(text)
in
    read
end

(* ---- Opening ----------------------------------------------------------------------------- *)

implement share_all() = g0uint_lor(FILE_SHARE_READ, g0uint_lor(FILE_SHARE_WRITE, FILE_SHARE_DELETE))

(* 10, 20, 40 and 80 ms. *)
implement patience_wait(left) = let
    val milliseconds = (
        if left >= 4 then
            10
        else if left = 3 then
            20
        else if left = 2 then
            40
        else
            80
    ): [m:pos | m <= 80] int(m)
in
    (* a wait that was cut short is as good: the call after it is the last or waits again *)
    seen_int(pause_microseconds(milliseconds * 1000))
end

fn opened_once(path: !Wide, way: OpenAs):<!ntm,!ref,!wrt> Opening = let
    val (opened | handle) = os_create_file(
        wide_ptr(path),
        way.access,
        way.share,
        the_null_ptr,
        way.how,
        way.flags,
        the_null_ptr
    )
in
    if handle = INVALID_HANDLE_VALUE then let
        prval None_v() = opened
    in
        NotOpened(win_fault(os_last_error()))
    end else let
        prval Some_v(held) = opened
    in
        Opened(held | handle)
    end
end

fun opened_patiently{k:nat | k <= 4} .<k>. (path: !Wide, way: OpenAs, left: int(k)):<1> Opening =
    case+ opened_once(path, way) of
    | ~Opened(held | handle) => Opened(held | handle)
    | ~NotOpened(fault) => (
            case+ fault of
            | FaultHeld() =>
                if left > 0 then let
                    val () = patience_wait(left)
                in
                    opened_patiently(path, way, left - 1)
                end else
                    NotOpened(FaultHeld())
            | FaultNothing() => NotOpened(FaultNothing())
            | FaultNoName() => NotOpened(FaultNoName())
            | FaultRefused() => NotOpened(FaultRefused())
            | FaultUnknown() => NotOpened(FaultUnknown())
            | FaultOther() => NotOpened(FaultOther())
        )

implement open_wide(path, way) = opened_patiently(path, way, PATIENCE_STEPS)

implement open_path(path, way) =
    case+ wide_path(path) of
    | ~WideRefused() => NotOpened(FaultNoName())
    | ~WideReady(w) => let
            val opening = open_wide(w, way)
            val () = wide_free(w)
        in
            opening
        end

(* ---- Bytes --------------------------------------------------------------------------------- *)

(* The bytes a call says it moved: none for a count beyond what was asked. *)
fn bytes_moved{n:nat}(moved: uint, n: int(n)):<> [r:int | ~1 <= r; r <= n] int(r) = let
    val moved = int_word(g0uint2int_uint_int(moved))
in
    if moved < 0 then
        ~1
    else if moved <= n then
        moved
    else
        ~1
end

(* The room of n bytes is at bytes: the two faces below hold the proof of it. *)
fn read_asked{h:addr}{n:pos}(
    pf: !Held(h) | handle: ptr(h),
    bytes: ptr,
    n: int(n)
):<!wrt> [r:int | ~1 <= r; r <= n] int(r) = let
    var moved: uint?
in
    if os_read_file(pf | handle, bytes, i2u(n), moved, the_null_ptr) != 0 then let
        prval () = opt_unsome(moved)
    in
        bytes_moved(moved, n)
    end else let
        prval () = opt_unnone(moved)
    in
        ~1
    end
end

implement handle_read(pf | handle, b, n) = read_asked(pf | handle, bufn_ptr(b), n)

implement handle_read_array(pf, at | handle, bytes, n) = read_asked(pf | handle, bytes, n)

fn write_asked{h:addr}{n:pos}(
    pf: !Held(h) | handle: ptr(h),
    bytes: ptr,
    n: int(n)
):<!wrt> [r:int | ~1 <= r; r <= n] int(r) = let
    var moved: uint?
in
    if os_write_file(pf | handle, bytes, i2u(n), moved, the_null_ptr) != 0 then let
        prval () = opt_unsome(moved)
    in
        bytes_moved(moved, n)
    end else let
        prval () = opt_unnone(moved)
    in
        ~1
    end
end

(* The n bytes at bytes from the one numbered o on (the two faces below hold the proof of n). *)
fun write_rest{h:addr}{n:nat | n <= SZ_MAX}{o:nat | o <= n} .<n-o>. (
    pf: !Held(h) | handle: ptr(h),
    bytes: ptr,
    o: int(o),
    n: int(n)
):<!wrt> Effected =
    if o >= n then
        EffectDone()
    else let
        val got = write_asked(pf | handle, ptr_add<byte>(bytes, o), n - o)
    in
        if got > 0 then
            write_rest(pf | handle, bytes, o + got, n)
        else
            (* a file that takes no byte: asking again would not end *)
            EffectFailed(IngressIoFailed())
    end

implement handle_write(pf | handle, b, n) = write_rest(pf | handle, bufn_ptr(b), 0, n)

implement handle_write_array(pf, at | handle, bytes, n) = write_rest(pf | handle, bytes, 0, n)

implement handle_finish(pf | handle, written) = let
    val kept = (
        case+ written of
        | ~EffectDone() => nonzero_is_done(int_word(os_flush_file(pf | handle)))
        | ~EffectFailed(e) => EffectFailed(e)
    ): Effected
    val closed = int_word(os_close_handle(pf | handle))
in
    case+ kept of
    | ~EffectDone() => nonzero_is_done(closed)
    | ~EffectFailed(e) => EffectFailed(e)
end

(* no action: the handle is gone either way *)
implement handle_close(pf | handle) = seen_int(int_word(os_close_handle(pf | handle)))

(* ---- What is there -------------------------------------------------------------------------- *)

fn has_bits(word: uint, bits: uint):<> bool = g0uint_land(word, bits) = bits

(* The bit of a tag that says the reparse point stands for another name (IsReparseTagNameSurrogate). *)
macdef TAG_NAME_SURROGATE = 0x20000000u

implement is_link_tag(attributes, tag) =
    if has_bits(attributes, FILE_ATTRIBUTE_REPARSE_POINT) then
        has_bits(tag, TAG_NAME_SURROGATE)
    else
        false

implement found_nothing(fault) =
    @{
        exists = false,
        fault = fault,
        directory = false,
        link = false,
        created = 0LL,
        written = 0LL,
        size = 0LL,
        device = 0ULL,
        inode = 0ULL
    }

(* A reparse point whose tag is not told counts as a link: nothing goes through one unseen. *)
fn is_link{h:addr}(pf: !Held(h) | handle: ptr(h), attributes: uint):<!wrt> bool =
    if has_bits(attributes, FILE_ATTRIBUTE_REPARSE_POINT) then let
        var tag: FileTag?
    in
        if os_file_tag(
            pf | handle,
            FileAttributeTagInfo,
            tag,
            g1uint2uint_size_uint(sizeof<FileTag>)
        )
            != 0
        then let
            prval () = opt_unsome(tag)
            val link = is_link_tag(tag.FileAttributes, tag.ReparseTag)
            prval () = topize(tag)
        in
            link
        end else let
            prval () = opt_unnone(tag)
        in
            true
        end
    end else
        false

typedef FileName = @{
    device = ullint,
    inode = ullint
}

fn wide_word(high: uint, low: uint):<> ullint =
    g0uint_lor(g0uint_lsl(g0uint2uint_uint_ullint(high), 32), g0uint2uint_uint_ullint(low))

(* The name of the file among all: its volume and its number there. A number of 128 bits (ReFS) is told as 64
   of them, both halves in it; on every other file system the upper half is 0. One that has no such number
   tells the older one of 64 bits. *)
fn name_of{h:addr}(pf: !Held(h) | handle: ptr(h), facts: &FileFacts):<!wrt> FileName = let
    var id: FileId?
in
    if os_file_id(pf | handle, FileIdInfo, id, i2u(FILE_ID_BYTES)) != 0 then let
        prval () = opt_unsome(id)
        val name = @{device = id.[0], inode = g0uint_lxor(id.[1], id.[2])}: FileName
        prval () = topize(id)
    in
        name
    end else let
        prval () = opt_unnone(id)
    in
        @{
            device = g0uint2uint_uint_ullint(facts.dwVolumeSerialNumber),
            inode = wide_word(facts.nFileIndexHigh, facts.nFileIndexLow)
        }
    end
end

fn time_in(time: &FileTime):<> Ticks =
    ticks_of_words(word_of(time.dwHighDateTime), word_of(time.dwLowDateTime))

fn found_in{h:addr}(pf: !Held(h) | handle: ptr(h), facts: &FileFacts):<!wrt> Found = let
    val attributes = facts.dwFileAttributes
    val link = is_link(pf | handle, attributes)
    val name = name_of(pf | handle, facts)
in
    @{
        exists = true,
        fault = FaultOther(),
        directory = has_bits(attributes, FILE_ATTRIBUTE_DIRECTORY),
        link = link,
        created = time_in(facts.ftCreationTime),
        written = time_in(facts.ftLastWriteTime),
        size = ticks_of_words(word_of(facts.nFileSizeHigh), word_of(facts.nFileSizeLow)),
        device = name.device,
        inode = name.inode
    }
end

implement found_of(pf | handle) = let
    var facts: FileFacts?
in
    if os_file_facts(pf | handle, facts) != 0 then let
        prval () = opt_unsome(facts)
        val found = found_in(pf | handle, facts)
        prval () = topize(facts)
    in
        found
    end else let
        prval () = opt_unnone(facts)
    in
        found_nothing(win_fault(os_last_error()))
    end
end

fn flags_for(rule: LinkRule):<> uint =
    case+ rule of
    | LinkFollowed() => FILE_FLAG_BACKUP_SEMANTICS
    | LinkItself() => g0uint_lor(FILE_FLAG_BACKUP_SEMANTICS, FILE_FLAG_OPEN_REPARSE_POINT)

(* Only the attributes are asked for: a file another program holds for itself is told of all the same. *)
implement found_at(path, rule) = let
    val way = @{
        access = FILE_READ_ATTRIBUTES,
        share = share_all(),
        how = OPEN_EXISTING,
        flags = flags_for(rule)
    }: OpenAs
in
    case+ open_path(path, way) of
    | ~NotOpened(fault) => found_nothing(fault)
    | ~Opened(held | handle) => let
            val found = found_of(held | handle)
            val () = handle_close(held | handle)
        in
            found
        end
end

(* ---- Removal ----------------------------------------------------------------------------------- *)

(* The name goes at once where the volume can do that; elsewhere with the last handle of the file. *)
fn removal_asked{h:addr}(pf: !Held(h) | handle: ptr(h)):<!wrt> Effected = let
    var word: uint = g0uint_lor(FILE_DISPOSITION_FLAG_DELETE, FILE_DISPOSITION_FLAG_POSIX_SEMANTICS)
in
    if int_word(os_set_removed(
        pf | handle,
        FileDispositionInfoEx,
        word,
        g1uint2uint_size_uint(sizeof<uint>)
    ))
        <> 0
    then
        EffectDone()
    else
        case+ win_fault(os_last_error()) of
        | FaultUnknown() => let
                val () = word := 1u
            in
                nonzero_is_done(int_word(os_set_removed(
                    pf | handle,
                    FileDispositionInfo,
                    word,
                    g1uint2uint_size_uint(sizeof<uint>)
                )))
            end
        | FaultNothing() => EffectFailed(IngressIoFailed())
        | FaultNoName() => EffectFailed(IngressIoFailed())
        | FaultHeld() => EffectFailed(IngressIoFailed())
        | FaultRefused() => EffectFailed(IngressIoFailed())
        | FaultOther() => EffectFailed(IngressIoFailed())
end

fn is_of_kind(found: Found, kind: Removal):<> bool =
    if not(found.exists) then
        false
    else
        case+ kind of
        | RemovalOfFile() => if found.directory then found.link else true
        | RemovalOfDirectory() => if found.directory then not(found.link) else false

implement handle_removed(pf | handle, kind) = let
    val asked = (
        if is_of_kind(found_of(pf | handle), kind) then
            removal_asked(pf | handle)
        else
            EffectFailed(IngressIoFailed())
    ): Effected
    val () = handle_close(pf | handle)
in
    asked
end
