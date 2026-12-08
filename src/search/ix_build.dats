#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef IX_EXTRACT_DOC_FBUF_INITIAL_BYTES = 256
macdef IX_EXTRACT_DOC_OMAP_INITIAL_BYTES = 256
macdef HANDLE_DIR_CHILD_NAME_INITIAL_BYTES = 256

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "search/ix_store.sats"
staload "search/ix_fold.sats"
staload "search/ix_build.sats"
staload "data_ast/syntax/ast_dump.sats"
staload "ui_workspace/common/ui_common.sats"

fun iand(a: int, n: int): int = anth_iand(a, n)

(* The folded text holds f bytes inside its capacity c (checked once per leaf);
   every trigram at p has p + 3 <= f, so its three bytes are in range. *)
fun feed_trigrams{c,f,p,fi:nat | f <= c; p <= f; c <= SZ_MAX} .<f-p>. (
    ixb: &Buf >> _,
    fid: int(fi),
    fbuf: !BufN(c),
    f: int(f),
    p: int(p)
): void =
    if p + 3 <= f then let
        (* false: the filter holds no bytes for this file, which it then never excludes *)
        val _ = ix_bloom_set_bytes(
            ixb,
            fid,
            bufn_get(fbuf, p),
            bufn_get(fbuf, p + 1),
            bufn_get(fbuf, p + 2)
        )
    in
        feed_trigrams(ixb, fid, fbuf, f, p + 1)
    end else
        ()

fun feed_checked{c,fi:nat | c <= SZ_MAX}(ixb: &Buf >> _, fid: int(fi), fbuf: !BufN(c)): void =
    feed_trigrams(ixb, fid, fbuf, bufn_len(fbuf), 0)

(* The leaf's range is read through the document's gate; a part shorter than a trigram feeds
   nothing (its fold is never longer than the part). *)
fun feed_bloom_leaf{nD1,tD1,fi:nat}(
    d: !DocOf(nD1, tD1),
    fid: int(fi),
    ixb: &Buf >> _,
    cs: int,
    ce: int,
    fbuf: &Buf >> _,
    omap: &Buf >> _
): void = let
    val @(s, e) = doc_span(d, cs, ce)
in
    if e - s >= 3 then let
        val () = buf_clear(fbuf)
        val () = buf_clear(omap)
        val () = fold_span_doc(d, s, e, fbuf, omap)
        val () = buf_index_var(fbuf)
        val () = feed_checked(ixb, fid, fbuf)
        val () = buf_unindex_var(fbuf)
    in
    end else
        ()
end

(* The folded text of the part [cs, ce) of the document is appended to the pool; the result is
   its offset and length there. *)
fun fold_into_pool{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    cs: int,
    ce: int,
    ixp: &Buf >> _,
    omap: &Buf >> _
): @(Sz, int) = let
    val toff = buf_len(ixp)
    val () = buf_clear(omap)
    val @(s, e) = doc_span(d, cs, ce)
    val () = fold_span_doc(d, s, e, ixp, omap)
in
    @(toff, buf_len(ixp) - toff)
end

fun extract_heading{nD1,tD1:nat}{i:nat | i < nD1}(
    d: !DocOf(nD1, tD1),
    fid: int,
    i: int(i),
    k: NodeKind,
    ixs: &Buf >> _,
    ixp: &Buf >> _,
    omap: &Buf >> _
): void = let
    val cs0 = doc_node_cstart_at(d, i)
    val ce0 = doc_node_cend_at(d, i)
    val cs =
        if igt(ce0, cs0) then
            cs0
        else
            doc_node_start_at(d, i)
    val ce =
        if igt(ce0, cs0) then
            ce0
        else
            doc_node_end_at(d, i)
    val @(toff, tlen) = fold_into_pool(d, cs, ce, ixp, omap)
    val line = doc_line_of(d, cs)
    val aux = doc_node_aux_at(d, i)
in
    ix_sym_add(
        ixs,
        fid,
        kind_code(k),
        doc_node_start_at(d, i),
        doc_node_end_at(d, i),
        line,
        toff,
        tlen,
        aux
    )
end

fun extract_child_sym{nD1,tD1:nat}{i:nat | i < nD1}(
    d: !DocOf(nD1, tD1),
    fid: int,
    i: int(i),
    k: NodeKind,
    ck: NodeKind,
    aux: int,
    ixs: &Buf >> _,
    ixp: &Buf >> _,
    omap: &Buf >> _
): void = let
    val c = doc_find_child(d, i, ck)
in
    case+ node_ix(doc_node_count(d), c) of
    | @{found = false, at = _} => ()
    | @{found = true, at = c} => let
            val cs = doc_node_start_at(d, c)
            val ce = doc_node_end_at(d, c)
            val @(toff, tlen) = fold_into_pool(d, cs, ce, ixp, omap)
            val line = doc_line_of(d, cs)
        in
            ix_sym_add(
                ixs,
                fid,
                kind_code(k),
                doc_node_start_at(d, i),
                doc_node_end_at(d, i),
                line,
                toff,
                tlen,
                aux
            )
        end
end

fun extract_sym_leaf{nD1,tD1:nat}{i:nat | i < nD1}(
    d: !DocOf(nD1, tD1),
    fid: int,
    i: int(i),
    k: NodeKind,
    aux: int,
    ixs: &Buf >> _,
    ixp: &Buf >> _,
    omap: &Buf >> _
): void = let
    val cs = doc_node_start_at(d, i)
    val ce = doc_node_end_at(d, i)
    val @(toff, tlen) = fold_into_pool(d, cs, ce, ixp, omap)
    val line = doc_line_of(d, cs)
in
    ix_sym_add(ixs, fid, kind_code(k), cs, ce, line, toff, tlen, aux)
end

fun extract_one_sym{nD1,tD1:nat}{i:nat | i < nD1}(
    d: !DocOf(nD1, tD1),
    fid: int,
    i: int(i),
    k: NodeKind,
    ixs: &Buf >> _,
    ixp: &Buf >> _,
    omap: &Buf >> _
): void =
    if is_heading(k) then
        extract_heading(d, fid, i, k, ixs, ixp, omap)
    else if is_kind(k, KTag) then
        extract_sym_leaf(d, fid, i, k, 0, ixs, ixp, omap)
    else if is_kind(k, KWiki) then
        extract_child_sym(d, fid, i, k, KWikiTarget, 0, ixs, ixp, omap)
    else if is_kind(k, KLink) then
        extract_child_sym(d, fid, i, k, KLinkDest, 0, ixs, ixp, omap)
    else if is_kind(k, KTask) then
        extract_sym_leaf(d, fid, i, k, doc_node_aux_at(d, i), ixs, ixp, omap)
    else if is_kind(k, KCallout) then
        extract_child_sym(d, fid, i, k, KInfo, doc_node_aux_at(d, i), ixs, ixp, omap)
    else if is_kind(k, KCode) then
        extract_child_sym(d, fid, i, k, KInfo, 0, ixs, ixp, omap)
    else
        ()

fun is_searchable_leaf(k: NodeKind, flags: int): bool =
    if not(kind_is_leaf(k)) then
        false
    else if is_kind(k, KMark) orelse is_kind(k, KLinkDest) orelse is_kind(k, KLinkTitle) then
        false
    else if iand(flags, FL_READ_HIDDEN) != 0 then
        false
    else
        true

fun extract_node{nD1,tD1,fi:nat}{i:nat | i < nD1}(
    d: !DocOf(nD1, tD1),
    fid: int(fi),
    i: int(i),
    ixs: &Buf >> _,
    ixp: &Buf >> _,
    ixb: &Buf >> _,
    fbuf: &Buf >> _,
    omap: &Buf >> _
): void = let
    val k = doc_node_kind_at(d, i)
    val flags = doc_node_flags_at(d, i)
    val () = extract_one_sym(d, fid, i, k, ixs, ixp, omap)
    val () =
        if is_searchable_leaf(k, flags) then
            feed_bloom_leaf(d, fid, ixb, doc_node_start_at(d, i), doc_node_end_at(d, i), fbuf, omap)
        else
            ()
in
end

(* Each step extracts one of the n nodes. *)
fun extract_loop{nD1,tD1,fi:nat}{i:nat | i <= nD1} .<nD1-i>. (
    d: !DocOf(nD1, tD1),
    n: int(nD1),
    fid: int(fi),
    i: int(i),
    ixs: &Buf >> _,
    ixp: &Buf >> _,
    ixb: &Buf >> _,
    fbuf: &Buf >> _,
    omap: &Buf >> _
): void =
    if i >= n then
        ()
    else let
        prval () = doc_bounds(d)
        val () = extract_node(d, fid, i, ixs, ixp, ixb, fbuf, omap)
    in
        extract_loop(d, n, fid, i + 1, ixs, ixp, ixb, fbuf, omap)
    end

implement ix_extract_doc(d, fid, ixs, ixp, ixb) = let
    val n = doc_node_count(d)
    var fbuf = buf_make(IX_EXTRACT_DOC_FBUF_INITIAL_BYTES)
    var omap = buf_make(IX_EXTRACT_DOC_OMAP_INITIAL_BYTES)
    val () = extract_loop(d, n, fid, 0, ixs, ixp, ixb, fbuf, omap)
    val () = buf_free(omap)
    val () = buf_free(fbuf)
in
end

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
): natLt(16777213) =
    if i >= e then
        h
    else
        hash_bytes(b, i + 1, e, (h * PATH_HASH_MULTIPLIER + bufn_get(b, i)) % PATH_HASH_MODULUS)

(* The probed path hashes from byte 0. *)
fun hash_whole{c:nat | c <= SZ_MAX}(b: !BufN(c)): natLt(16777213) =
    hash_bytes(b, 0, bufn_len(b), PATH_HASH_SEED)

(* The gate of a stored path range: record i's offset and length words read against the
   pool. The range [o, o + l) inside the pool, or the typed sentinel ~1 (a record whose range
   is outside the pool is not indexable). *)
fun path_range{n,c:nat | c <= SZ_MAX}{i:nat | i < n}(
    ixf: !IxFilesOf(n),
    ixp: !BufN(c),
    fid: int(i)
): [o,l:int | (0 <= o && 0 <= l && o + l <= c) || (o == ~1 && l == 0)] @(int(o), int(l)) = let
    val o = ix_file_get(ixf, fid, IX_F_PATHOFF)
    val l = ix_file_get(ixf, fid, IX_F_PATHLEN)
in
    if o >= 0 then (
        if l >= 0 then (
            if l <= bufn_capacity(ixp) - o then
                @(o, l)
            else
                @(~1, 0)
        ) else
            @(~1, 0)
    ) else
        @(~1, 0)
end

fun path_match{c,pc,o,l,i:nat | o + l <= c; l <= pc; i <= l; c <= SZ_MAX} .<l-i>. (
    ixp: !BufN(c),
    o: int(o),
    p: !BufN(pc),
    l: int(l),
    i: int(i)
): bool =
    if i >= l then
        true
    else if ine(bufn_get(ixp, o + i), bufn_get(p, i)) then
        false
    else
        path_match(ixp, o, p, l, i + 1)

(* Record i holds the probed path: its stored range has the path's length and the same bytes. *)
fun same_path_at{n,c,pc:nat | c <= SZ_MAX; pc <= SZ_MAX}{i:nat | i < n}(
    ixf: !IxFilesOf(n),
    ixp: !BufN(c),
    fid: int(i),
    path: !BufN(pc)
): bool = let
    val @(o, l) = path_range(ixf, ixp, fid)
in
    if o >= 0 then (
        if l = bufn_len(path) then
            path_match(ixp, o, path, l, 0)
        else
            false
    ) else
        false
end

(* A slot of a table of capacity tc is a word index k with 4k + 4 <= tc. The
   table has tc / 4 slots; the successor wraps to slot 0 past the last one. *)
fun next_slot{tc,k:nat | 4 * k + 4 <= tc; tc <= SZ_MAX}(
    tc: int(tc),
    k: int(k)
): [j:nat | 4 * j + 4 <= tc] int(j) = if 4 * (k + 1) + 4 <= tc then k + 1 else 0

(* The stored entry is a record id + 1 read from the table: an entry naming no record of the
   catalog (outside 1..nf) is not a match. The result is the record or the typed sentinel ~1. *)
fun probe{nf,n,tc,c,pc,k:nat | 4 * k + 4 <= tc; tc <= SZ_MAX; c <= SZ_MAX; pc <= SZ_MAX} .<n>. (
    left: int(n),
    table: !BufN(tc),
    ixf: !IxFilesOf(nf),
    ixp: !BufN(c),
    path: !BufN(pc),
    slot: int(k)
): [r:int | ~1 <= r; r < nf] int(r) =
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

fun table_find{nf,tc,c,pc:nat | tc <= SZ_MAX; c <= SZ_MAX; pc <= SZ_MAX}(
    table: !BufN(tc),
    ixf: !IxFilesOf(nf),
    ixp: !BufN(c),
    path: !BufN(pc)
): [r:int | ~1 <= r; r < nf] int(r) = let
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
): [j:nat | 4 * j + 4 <= tc] int(j) =
    if left = 0 then
        slot
    else if ieq(bufn_get32(table, slot), 0) then
        slot
    else
        free_slot(left - 1, table, next_slot(bufn_capacity(table), slot))

fun put_hashed{tc,h:nat | tc <= SZ_MAX}(table: !BufN(tc), h: int(h), v: int): void = let
    val slots = bufn_capacity(table) / WORD32_BYTES
in
    if slots > 0 then
        bufn_set32(table, free_slot(slots, table, h % slots), v)
    else
        ()
end

(* A stored record whose path range is outside the pool is not indexed. *)
fun table_put{n,tc,c:nat | tc <= SZ_MAX; c <= SZ_MAX; 32 * n <= SZ_MAX}{i:nat | i < n}(
    table: !BufN(tc),
    ixf: !IxFilesOf(n),
    ixp: !BufN(c),
    fid: int(i)
): void = let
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
): void =
    if left = 0 then
        ()
    else let
        val () = table_put(table, ixf, ixp, fid)
    in
        table_fill(left - 1, table, ixf, ixp, fid + 1)
    end

fun table_find_open{nf:nat}(
    table: &Buf >> _,
    ixf: !IxFilesOf(nf),
    ixp: &Buf >> _,
    path: &Buf >> _
): [r:int | ~1 <= r; r < nf] int(r) = let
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

fun table_put_path{fi:nat | fi < SZ_MAX}(
    table: &Buf >> _,
    path: &Buf >> _,
    fid: int(fi)
): void = let
    val () = buf_index_var(table)
    val () = buf_index_var(path)
    val () = put_hashed(table, hash_whole(path), fid + 1)
    val () = buf_unindex_var(path)
in
    buf_unindex_var(table)
end

fun table_fill_open{n:nat}(table: &Buf >> _, ixf: !IxFilesOf(n), ixp: &Buf >> _): void = let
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
): [r:nat | r <= 2 * k + 1024] int(r) =
    if left = 0 then
        slots
    else if slots >= need then
        slots
    else
        table_slots(left - 1, 2 * slots, need)

(* At most half full: rebuilt at twice the size when it would pass that. The catalog's
   records fit a size (32 bytes each), so the need and the table bytes fit one too. *)
fun table_make{n:nat}(ixf: !IxFilesOf(n), ixp: &Buf >> _): Buf = let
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

fun table_reserve{n:nat}(table: &Buf >> _, ixf: !IxFilesOf(n), ixp: &Buf >> _): void =
    if (ix_file_count(ixf) + 1) * 2 < buf_len(table) / WORD32_BYTES then
        ()
    else let
        val () = buf_free(table)
        val () = table := table_make(ixf, ixp)
    in
        ()
    end

(* A known file: its stored size and mtime are compared and refreshed. *)
fun refresh_known{n:nat}{i:nat | i < n}(ixf: !IxFilesOf(n), i: int(i), sz: int, mt: int): void = let
    val prev_sz = ix_file_get(ixf, i, IX_F_SIZE)
    val prev_mt = ix_file_get(ixf, i, IX_F_MTIME)
    val changed = ine(prev_sz, sz) orelse ine(prev_mt, mt)
    val () =
        if changed then
            ix_file_set(ixf, i, IX_F_STATE, 1)
        else
            ()
    val () = ix_file_set(ixf, i, IX_F_SIZE, sz)
in
    ix_file_set(ixf, i, IX_F_MTIME, mt)
end

(* true when the table names a record of the catalog with this path (then refreshed). *)
fun refresh_if_known{n:nat}(
    ixf: !IxFilesOf(n),
    ixp: &Buf >> _,
    table: &Buf >> _,
    path: &Buf >> _,
    sz: int,
    mt: int
): bool = let
    val existing = table_find_open(table, ixf, ixp, path)
in
    if existing >= 0 then
        (refresh_known(ixf, existing, sz, mt); true)
    else
        false
end

fun register_file(
    ixf: &IxFiles >> _,
    ixp: &Buf >> _,
    table: &Buf >> _,
    path: &Buf >> _,
    sz: int,
    mt: int
): void =
    if refresh_if_known(ixf, ixp, table, path, sz, mt) then
        ()
    else let
        val poff = buf_len(ixp)
        val plen = buf_len(path)
        val () = buffer_append_range(ixp, path, 0, plen)
        val fid = ix_file_add(ixf, poff, plen, sz, mt, 1, 0, 0, 0)
        val () = table_reserve(table, ixf, ixp)
    in
        table_put_path(table, path, fid)
    end

(* A note's size and mtime as the walk registers them (os anth_size_mtime): -1 and -1 for a
   file that is gone, size -1 above 2 GiB. *)
fun stamp_size(st: !Option_vt(FileStamp)): int =
    case+ st of
    | Some_vt(x) =>
        if x.length > 2147483647L then
            ~1
        else
            g0int2int_lint_int(x.length)
    | None_vt() => ~1

fun stamp_mtime(st: !Option_vt(FileStamp)): int =
    case+ st of
    | Some_vt(x) => g0int2int_lint_int(x.seconds)
    | None_vt() => ~1

(* An empty name, or one whose first byte (inside its length) is a dot. *)
fun empty_or_dot{c:nat}(name: !BufN(c)): bool =
    if bufn_len(name) = 0 then
        true
    else
        ieq(bufn_get(name, 0), CHAR_DOT)

fun is_dot_or_empty(name: &Buf >> _): bool = let
    val () = buf_index_var(name)
    val r = empty_or_dot(name)
    val () = buf_unindex_var(name)
in
    r
end

fun frames_free{s,m:nat} .<s>. (fs: IxFrames(s, m)): void =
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
): [j:nat] Needs(nk_stamp, j) =
    if e = 0 then
        needs_reverse(acc)
    else
        case+ xs of
        | DirListNil() => needs_reverse(acc)
        | DirListCons(name, kind, rest) =>
            if scan_skip(name) then
                note_stamps(rest, e - 1, parent, acc)
            else (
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
            )

(* One step of the walk: the next entry of the top frame (a note registered with its stamp
   answer, a subdirectory listed in turn), or the frame done. *)
fun advance{s,m:nat} .<s,m>. (
    fs: IxFrames(s, m),
    table: Buf,
    ixf: &IxFiles >> _,
    ixp: &Buf >> _,
    trunc: &int >> _
): IxWalkStep =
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
        end else (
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
                    if is_dot_or_empty(nm) then let
                        val () = buf_free(nm)
                    in
                        advance(
                            IxFramesCons(dl, parent, more, e - 1, st, rest),
                            table,
                            ixf,
                            ixp,
                            trunc
                        )
                    end else (
                        case+ kind of
                        | KindDir() => let
                                val child = join2(parent, nm)
                                val () = buf_free(nm)
                            in
                                if dl > 0 then let
                                    val here = IxFramesCons(dl, parent, more, e - 1, st, rest)
                                in
                                    IxWalkDir(NeedDir(child), IxWalkOf(here, table, dl - 1))
                                end else let
                                    val () = trunc := 1
                                    val () = buf_free(child)
                                in
                                    advance(
                                        IxFramesCons(dl, parent, more, e - 1, st, rest),
                                        table,
                                        ixf,
                                        ixp,
                                        trunc
                                    )
                                end
                            end
                        | KindFile() =>
                            if ends(nm, ".md") then let
                                val () = buf_free(nm)
                            in
                                case+ st of
                                | ~AnswersCons(a, st2) => let
                                        val @(stamp, child) = answer_stamp_at(a)
                                        val sz = stamp_size(stamp)
                                        val mt = stamp_mtime(stamp)
                                        val () = (
                                            case+ stamp of
                                              ~Some_vt(_) => ()
                                            | ~None_vt() => ()
                                        )
                                        var tb = table
                                        var path = child
                                        val () = register_file(ixf, ixp, tb, path, sz, mt)
                                        val () = buf_free(path)
                                    in
                                        advance(
                                            IxFramesCons(dl, parent, more, e - 1, st2, rest),
                                            tb,
                                            ixf,
                                            ixp,
                                            trunc
                                        )
                                    end
                                | ~AnswersNil() => let
                                        (* every visited note was asked for: a missing answer is a fault, logged *)
                                        val () = println!(
                                            "event=ix_walk status=rejected reason=missing_stamp fallback=note_skipped"
                                        )
                                    in
                                        advance(
                                            IxFramesCons(
                                                dl,
                                                parent,
                                                more,
                                                e - 1,
                                                AnswersNil(),
                                                rest
                                            ),
                                            table,
                                            ixf,
                                            ixp,
                                            trunc
                                        )
                                    end
                            end else let
                                val () = buf_free(nm)
                            in
                                advance(
                                    IxFramesCons(dl, parent, more, e - 1, st, rest),
                                    table,
                                    ixf,
                                    ixp,
                                    trunc
                                )
                            end
                    )
                end
        )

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
