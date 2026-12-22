#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "search/ix_store.sats"
staload "search/ix_build.sats"
staload "ui_workspace/common/ui_common.sats"

(* Path index for the walk: open addressing over 32-bit slots holding fid+1
   (0 = empty). Replaces a scan of every known file per directory entry, which
   made cataloging a 5000-note vault quadratic in the number of files.
   The table, the path pool and the probed path are viewed through their
   capacities for one lookup; each stored range is read by its gate (path_range). *)
macdef PATH_HASH_MODULUS = 16777213
macdef PATH_HASH_MULTIPLIER = 31
macdef PATH_TABLE_MIN_SLOTS = 1024
macdef PATH_HASH_SEED = 7

(* The hash stays below the modulus, so h * 31 plus a byte fits an int. *)
fun hash_bytes{c,i,e:nat | e <= c; i <= e; c <= SZ_MAX} .<e-i>. (
    b: !BufN(c),
    i: int(i),
    e: int(e),
    h: natLt(16777213)
):<> natLt(16777213) =
    if i >= e then
        h
    else
        hash_bytes(b, i + 1, e, (h * PATH_HASH_MULTIPLIER + bufn_get(b, i)) % PATH_HASH_MODULUS)

(* The probed path hashes from byte 0. *)
fn hash_whole{c:nat | c <= SZ_MAX}(b: !BufN(c)):<> natLt(16777213) =
    hash_bytes(b, 0, bufn_len(b), PATH_HASH_SEED)

(* The gate of a stored path range: record i's offset and length words read against the
   pool. The range [o, o + l) inside the pool, or the typed sentinel ~1 (a record whose range
   is outside the pool is not indexable). *)
fn path_range{n,c:nat | c <= SZ_MAX}{i:nat | i < n}(
    ixf: !IxFilesOf(n),
    ixp: !BufN(c),
    fid: int(i)
):<!wrt> [o,l:int | (0 <= o && 0 <= l && o + l <= c) || (o == ~1 && l == 0)] @(int(o), int(l)) = let
    val r = ix_file_row(ixf, fid)
    val o = r.path_offset
    val l = r.path_length
in
    if l <= bufn_len(ixp) - o then
        @(o, l)
    else
        @(~1, 0)
end

fun path_match{c,pc,o,l,i:nat | o + l <= c; l <= pc; i <= l; c <= SZ_MAX} .<l-i>. (
    ixp: !BufN(c),
    o: int(o),
    p: !BufN(pc),
    l: int(l),
    i: int(i)
):<1> bool =
    if i >= l then
        true
    else if ine(bufn_get(ixp, o + i), bufn_get(p, i)) then
        false
    else
        path_match(ixp, o, p, l, i + 1)

(* Record i holds the probed path: its stored range has the path's length and the same bytes. *)
fn same_path_at{n,c,pc:nat | c <= SZ_MAX; pc <= SZ_MAX}{i:nat | i < n}(
    ixf: !IxFilesOf(n),
    ixp: !BufN(c),
    fid: int(i),
    path: !BufN(pc)
):<1> bool = let
    val @(o, l) = path_range(ixf, ixp, fid)
in
    if o < 0 then
        false
    else if l = bufn_len(path) then
        path_match(ixp, o, path, l, 0)
    else
        false
end

(* A slot of a table of capacity tc is a word index k with 4k + 4 <= tc. The
   table has tc / 4 slots; the successor wraps to slot 0 past the last one. *)
fn next_slot{tc,k:nat | 4 * k + 4 <= tc; tc <= SZ_MAX}(
    tc: int(tc),
    k: int(k)
):<> [j:nat | 4 * j + 4 <= tc] int(j) = if 4 * (k + 1) + 4 <= tc then k + 1 else 0

(* The stored entry is a record id + 1 read from the table: an entry naming no record of the
   catalog (outside 1..nf) is not a match. The result is the record or the typed sentinel ~1. *)
fun probe{nf,n,tc,c,pc,k:nat | 4 * k + 4 <= tc; tc <= SZ_MAX; c <= SZ_MAX; pc <= SZ_MAX} .<n>. (
    left: int(n),
    table: !BufN(tc),
    ixf: !IxFilesOf(nf),
    ixp: !BufN(c),
    path: !BufN(pc),
    slot: int(k)
):<1> [r:int | ~1 <= r; r < nf] int(r) =
    if left = 0 then
        ~1
    else let
        val entry = bufn_get32(table, slot)
    in
        if entry = 0 then
            ~1
        else if entry > 0 then (
            if entry <= ix_file_count(ixf) then (
                if same_path_at(ixf, ixp, entry - 1, path) then
                    entry - 1
                else
                    probe(left - 1, table, ixf, ixp, path, next_slot(bufn_capacity(table), slot))
            ) else
                probe(left - 1, table, ixf, ixp, path, next_slot(bufn_capacity(table), slot))
        ) else
            probe(left - 1, table, ixf, ixp, path, next_slot(bufn_capacity(table), slot))
    end

fn table_find{nf,tc,c,pc:nat | tc <= SZ_MAX; c <= SZ_MAX; pc <= SZ_MAX}(
    table: !BufN(tc),
    ixf: !IxFilesOf(nf),
    ixp: !BufN(c),
    path: !BufN(pc)
):<1> [r:int | ~1 <= r; r < nf] int(r) = let
    val slots = bufn_capacity(table) / WORD32_BYTES
in
    if slots > 0 then
        probe(slots, table, ixf, ixp, path, hash_whole(path) % slots)
    else
        ~1
end

fun free_slot{n,tc,k:nat | 4 * k + 4 <= tc; tc <= SZ_MAX} .<n>. (
    left: int(n),
    table: !BufN(tc),
    slot: int(k)
):<1> [j:nat | 4 * j + 4 <= tc] int(j) =
    if left = 0 then
        slot
    else if ieq(bufn_get32(table, slot), 0) then
        slot
    else
        free_slot(left - 1, table, next_slot(bufn_capacity(table), slot))

fn put_hashed{tc,h:nat | tc <= SZ_MAX}{v:pos}(table: !BufN(tc), h: int(h), v: int(v)):<1> void = let
    val slots = bufn_capacity(table) / WORD32_BYTES
in
    if slots > 0 then
        bufn_set32(table, free_slot(slots, table, h % slots), v)
    else
        ()
end

(* A stored record whose path range is outside the pool is not indexed. *)
fn table_put{n,tc,c:nat | tc <= SZ_MAX; c <= SZ_MAX; 32 * n <= SZ_MAX}{i:nat | i < n}(
    table: !BufN(tc),
    ixf: !IxFilesOf(n),
    ixp: !BufN(c),
    fid: int(i)
):<1> void = let
    val @(o, l) = path_range(ixf, ixp, fid)
in
    if o >= 0 then
        put_hashed(table, hash_bytes(ixp, o, o + l, PATH_HASH_SEED), fid + 1)
    else
        ()
end

(* left records remain from fid on, fid + left <= n: every id is below n. *)
fun table_fill{n,k,tc,c,i:nat | i + k <= n; tc <= SZ_MAX; c <= SZ_MAX; 32 * n <= SZ_MAX} .<k>. (
    left: int(k),
    table: !BufN(tc),
    ixf: !IxFilesOf(n),
    ixp: !BufN(c),
    fid: int(i)
):<1> void =
    if left = 0 then
        ()
    else let
        val () = table_put(table, ixf, ixp, fid)
    in
        table_fill(left - 1, table, ixf, ixp, fid + 1)
    end

fn table_find_open{nf:nat}(
    table: &Buf >> _,
    ixf: !IxFilesOf(nf),
    ixp: &Buf >> _,
    path: &Buf >> _
):<1> [r:int | ~1 <= r; r < nf] int(r) = let
    val () = buf_index_var(table)
    val () = buf_index_var(ixp)
    val () = buf_index_var(path)
    val found = table_find(table, ixf, ixp, path)
    val () = buf_unindex_var(path)
    val () = buf_unindex_var(ixp)
    val () = buf_unindex_var(table)
in
    found
end

fn table_put_path{fi:nat | fi < SZ_MAX}(
    table: &Buf >> _,
    path: &Buf >> _,
    fid: int(fi)
):<1> void = let
    val () = buf_index_var(table)
    val () = buf_index_var(path)
    val () = put_hashed(table, hash_whole(path), fid + 1)
    val () = buf_unindex_var(path)
in
    buf_unindex_var(table)
end

fn table_fill_open{n:nat}(table: &Buf >> _, ixf: !IxFilesOf(n), ixp: &Buf >> _):<1> void = let
    val () = buf_index_var(table)
    val () = buf_index_var(ixp)
    val () = table_fill(ix_file_count(ixf), table, ixf, ixp, 0)
    val () = buf_unindex_var(ixp)
in
    buf_unindex_var(table)
end

(* The slot count doubles from PATH_TABLE_MIN_SLOTS until it reaches need; it stays below
   2 * need + PATH_TABLE_MIN_SLOTS. *)
fun table_slots{n,s,k:nat | s <= 2 * k + 1024; k <= 67108864} .<n>. (
    left: int(n),
    slots: int(s),
    need: int(k)
):<> [r:nat | r <= 2 * k + 1024] int(r) =
    if left = 0 then
        slots
    else if slots >= need then
        slots
    else
        table_slots(left - 1, 2 * slots, need)

(* At most half full: rebuilt at twice the size when it would pass that. The catalog's
   records fit a size (32 bytes each), so the need and the table bytes fit one too. *)
fn table_make{n:nat}(ixf: !IxFilesOf(n), ixp: &Buf >> _):<1> Buf = let
    val files = ix_file_count(ixf)
    val slots = table_slots(32, PATH_TABLE_MIN_SLOTS, 2 * (files + 1))
    val bytes = WORD32_BYTES * slots
    var table: Buf = buf_make(bytes)
    val () = buf_zero(table)
    val () = buf_extend(table, bytes)
    val () = table_fill_open(table, ixf, ixp)
in
    table
end

fn table_reserve{n:nat}(table: &Buf >> _, ixf: !IxFilesOf(n), ixp: &Buf >> _):<1> void =
    if (ix_file_count(ixf) + 1) * 2 < buf_len(table) / WORD32_BYTES then
        ()
    else let
        val () = buf_free(table)
        val () = table := table_make(ixf, ixp)
    in
        ()
    end

(* A known file: its stored size and mtime are compared and refreshed. *)
fn refresh_known{n:nat}{i:nat | i < n}(
    ixf: !IxFilesOf(n),
    i: int(i),
    sz: !FileSize,
    mt: llint
):<1> void = let
    val same_sz = ix_file_size_is(ixf, i, sz)
    val prev_mt = ix_file_mtime(ixf, i)
    val changed = not(same_sz) orelse prev_mt != mt
    val () =
        if changed then
            ix_file_set_state(ixf, i, 1)
        else
            ()
    val () = ix_file_set_size(ixf, i, sz)
in
    ix_file_set_mtime(ixf, i, mt)
end

(* true when the table names a record of the catalog with this path (then refreshed). *)
fn refresh_if_known{n:nat}(
    ixf: !IxFilesOf(n),
    ixp: &Buf >> _,
    table: &Buf >> _,
    path: &Buf >> _,
    sz: !FileSize,
    mt: llint
):<1> bool = let
    val existing = table_find_open(table, ixf, ixp, path)
in
    if existing >= 0 then
        (refresh_known(ixf, existing, sz, mt); true)
    else
        false
end

(* A new file is appended; a catalog of 2^26 - 1 records takes no more: false, and the
   walk marks the catalog cut. *)
fn register_in{n:nat}(
    ixf: &IxFilesOf(n) >> IxFiles,
    ixp: &Buf >> _,
    table: &Buf >> _,
    path: &Buf >> _,
    sz: FileSize,
    mt: llint
):<1> bool =
    if refresh_if_known(ixf, ixp, table, path, sz, mt) then
        (ix_file_size_free(sz); true)
    else let
        val poff = buf_len(ixp)
        val plen = buf_len(path)
    in
        if ix_files_room(ixf) then let
            val () = buffer_append_range_of(ixp, path, 0, plen)
            val fid = ix_file_add(ixf, poff, plen, sz, mt, 1, 0, 0, 0)
            val () = table_reserve(table, ixf, ixp)
            val () = table_put_path(table, path, fid)
        in
            true
        end else let
            val () = ix_file_size_free(sz)
        in
            false
        end
    end

fn register_file(
    ixf: &IxFiles >> _,
    ixp: &Buf >> _,
    table: &Buf >> _,
    path: &Buf >> _,
    sz: FileSize,
    mt: llint
):<1> bool = register_in(ixf, ixp, table, path, sz, mt)

(* A note's size and mtime as the walk registers them: size unknown and mtime -1 for a
   file that is gone, size unknown above 2 GiB. The mtime is the stat seconds whole (64 bits). *)
fn stamp_size(st: !Option_vt(FileStamp)):<> FileSize =
    case+ st of
    | Some_vt(x) =>
        if x.length > 2147483647L then
            SizeUnknown()
        else let
            val bytes = int_of_llint(llint_of_any_int(g0int2int_lint_int(x.length)))
        in
            if bytes >= 0 then
                SizeKnown(bytes)
            else
                SizeUnknown()
        end
    | None_vt() => SizeUnknown()

fn stamp_mtime(st: !Option_vt(FileStamp)):<> llint =
    case+ st of
    | Some_vt(x) => g0int2int_lint_llint(x.seconds)
    | None_vt() => g0int2int_int_llint(~1)

(* An empty name, or one whose first byte (inside its length) is a dot. *)
fn empty_or_dot{c:nat}(name: !BufN(c)):<1> bool =
    if bufn_len(name) = 0 then
        true
    else
        ieq(bufn_get(name, 0), CHAR_DOT)

fn is_dot_or_empty(name: &Buf >> _):<1> bool = let
    val () = buf_index_var(name)
    val r = empty_or_dot(name)
    val () = buf_unindex_var(name)
in
    r
end

fun frames_free{s,m:nat} .<s>. (fs: IxFrames(s, m)):<1> void =
    case+ fs of
    | ~IxFramesNil() => ()
    | ~IxFramesCons(d, path, xs, e, st, rest) => let
            val () = buf_free(path)
            val () = dir_list_free(xs)
            val () = answers_free(st)
        in
            frames_free(rest)
        end

implement ix_walk_free(w) = let
    val+ ~IxWalkOf(fs, table, d) = w
    val () = buf_free(table)
in
    frames_free(fs)
end

(* The notes among the first e entries of a listing (the entries the walk visits), each
   asked for its stamp, in listing order. *)
fun note_stamps{m,e,k:nat} .<m>. (
    xs: !DirList(m),
    e: int(e),
    parent: !Buf,
    acc: Needs(nk_stamp, k)
):<1> [j:nat] Needs(nk_stamp, j) =
    if e = 0 then
        needs_reverse(acc)
    else
        case+ xs of
        | DirListNil() => needs_reverse(acc)
        | DirListCons(name, kind, rest) =>
            if scan_skip(name) then
                note_stamps(rest, e - 1, parent, acc)
            else
                case+ kind of
                | KindDir() => note_stamps(rest, e - 1, parent, acc)
                | KindFile() =>
                    if ends(name, ".md") then
                        note_stamps(
                            rest,
                            e - 1,
                            parent,
                            NeedsCons(NeedStamp(join2(parent, name)), acc)
                        )
                    else
                        note_stamps(rest, e - 1, parent, acc)

(* An entry the walk does not visit: a dot name, or a file that is not a note. *)
fn passed_over(name: &Buf >> _, kind: FileKind):<1> bool =
    if is_dot_or_empty(name) then
        true
    else
        case+ kind of
        | KindDir() => false
        | KindFile() => not(ends(name, ".md"))

(* Registers the next visited note with its stamp answer: whether the catalog took it, and the
   answers that are left. *)
fn register_note{k:nat}(
    ixf: &IxFiles >> _,
    ixp: &Buf >> _,
    table: &Buf >> _,
    answers: Answers(nk_stamp, k)
):<1> [j:nat] @(bool, Answers(nk_stamp, j)) =
    case+ answers of
    | ~AnswersCons(a, later) => let
            val @(stamp, child) = answer_stamp_at(a)
            val sz = stamp_size(stamp)
            val mt = stamp_mtime(stamp)
            val () = (
                case+ stamp of
                | ~Some_vt(_) => ()
                | ~None_vt() => ()
            )
            var path = child
            val taken = register_file(ixf, ixp, table, path, sz, mt)
            val () = buf_free(path)
        in
            @(taken, later)
        end
    | ~AnswersNil() => let
            (* every visited note was asked for: a missing answer is a fault, logged *)
            val () =
                println!("event=ix_walk status=rejected reason=missing_stamp fallback=note_skipped")
        in
            @(true, AnswersNil())
        end

(* One step of the walk: the next entry of the top frame (a note registered with its stamp
   answer, a subdirectory listed in turn), or the frame done. *)
fun advance{s,m:nat} .<s,m>. (
    fs: IxFrames(s, m),
    table: Buf,
    ixf: &IxFiles >> _,
    ixp: &Buf >> _,
    trunc: &int >> _
):<1> IxWalkStep =
    case+ fs of
    | ~IxFramesNil() => let
            val () = buf_free(table)
        in
            IxWalkDone()
        end
    | ~IxFramesCons(dl, parent, xs, e, st, rest) =>
        if e = 0 then let
            (* more entries than the budget: the rest of this directory is not walked *)
            val () = trunc := 1
            val () = buf_free(parent)
            val () = dir_list_free(xs)
            val () = answers_free(st)
        in
            advance(rest, table, ixf, ixp, trunc)
        end else
            case+ xs of
            | ~DirListNil() => let
                    val () = buf_free(parent)
                    val () = answers_free(st)
                in
                    advance(rest, table, ixf, ixp, trunc)
                end
            | ~DirListCons(name, kind, more) => let
                    var nm = name
                in
                    if passed_over(nm, kind) then let
                        val () = buf_free(nm)
                    in
                        advance(
                            IxFramesCons(dl, parent, more, e - 1, st, rest),
                            table,
                            ixf,
                            ixp,
                            trunc
                        )
                    end else
                        case+ kind of
                        | KindDir() => let
                                val child = join2(parent, nm)
                                val () = buf_free(nm)
                                val here = IxFramesCons(dl, parent, more, e - 1, st, rest)
                            in
                                if dl > 0 then
                                    IxWalkDir(NeedDir(child), IxWalkOf(here, table, dl - 1))
                                else let
                                    val () = trunc := 1
                                    val () = buf_free(child)
                                in
                                    advance(here, table, ixf, ixp, trunc)
                                end
                            end
                        | KindFile() => let
                                val () = buf_free(nm)
                                var tb = table
                                val @(taken, later) = register_note(ixf, ixp, tb, st)
                                val () = if taken then () else trunc := 1
                            in
                                advance(
                                    IxFramesCons(dl, parent, more, e - 1, later, rest),
                                    tb,
                                    ixf,
                                    ixp,
                                    trunc
                                )
                            end
                end

implement ix_walk_start(vault, ixf, ixp) = let
    val table = table_make(ixf, ixp)
in
    IxWalkDir(NeedDir(need_path_of(vault)), IxWalkOf(IxFramesNil(), table, MAX_INDEX_DEPTH))
end

(* A listing arrives: its notes are asked for their stamps (nothing to ask: the walk goes on);
   a directory that cannot be opened is skipped. *)
implement ix_walk_resume(w, a, ixf, ixp, trunc) = let
    val+ ~IxWalkOf(fs, table, dl) = w
    val @(r, path) = answer_dir_at(a)
in
    case+ r of
    | ~DirListed(xs) => let
            val stamps = note_stamps(xs, MAX_INDEX_FILES + 1, path, NeedsNil())
        in
            case+ stamps of
            | ~NeedsNil() => advance(
                    IxFramesCons(dl, path, xs, MAX_INDEX_FILES + 1, AnswersNil(), fs),
                    table,
                    ixf,
                    ixp,
                    trunc
                )
            | NeedsCons(_, _) => IxWalkStamps(
                    stamps,
                    IxWalkOf(
                        IxFramesCons(dl, path, xs, MAX_INDEX_FILES + 1, AnswersNil(), fs),
                        table,
                        0
                    )
                )
        end
    | ~DirMissing() => let
            val () = buf_free(path)
        in
            advance(fs, table, ixf, ixp, trunc)
        end
end

(* The stamps of the top frame's notes arrive: the walk goes on through that directory. *)
implement ix_walk_stamped(w, a, ixf, ixp, trunc) = let
    val+ ~IxWalkOf(fs, table, dl) = w
in
    case+ fs of
    | ~IxFramesCons(d, parent, xs, e, st, rest) => let
            val () = answers_free(st)
        in
            advance(IxFramesCons(d, parent, xs, e, a, rest), table, ixf, ixp, trunc)
        end
    | ~IxFramesNil() => let
            val () = answers_free(a)
            val () = buf_free(table)
        in
            IxWalkDone()
        end
end
