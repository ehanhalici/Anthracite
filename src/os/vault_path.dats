#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "foundation/arith.sats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/fs_buf.sats"
staload "os/cstr.sats"
staload "effect/need.sats"
staload "os/vault_path.sats"

#define NAME_BYTES 256
#define MD_SUFFIX_BYTES 3

(* ---- byte strings in Buf (length = buf_len, NUL kept past the end) ---- *)
(* A directory entry name is read into NAME_BYTES bytes; its length is a natural up to that. *)
typedef EntryLength = natLte(NAME_BYTES)
(* One directory is read for at most VAULT_SEARCH_ENTRIES entries (a natural
   counter, not a fuel budget); a larger directory is not searched past that. *)
#define VAULT_SEARCH_ENTRIES 1000000
(* The subdirectories remembered while one directory is read: at most one an entry. *)
typedef Remembered = natLte(VAULT_SEARCH_ENTRIES)

fn cstring(b: &Buf >> _):<!wrt> string = let
    val () = buf_terminate(b)
in
    buf_cstr(b)
end

(* The bytes [start, stop) of src when the window is non-empty and inside its length (the
   proven copy of buf_append_range); an empty window appends nothing. *)
fn append_window{m:nat}(dst: &Buf >> _, src: !BufN(m), start: Sz, stop: Sz):<1> void = let
    val n = bufn_len(src)
in
    if start < stop then (
        if stop <= n then
            buf_append_range(dst, src, start, stop - start)
        else
            ()
    ) else
        ()
end

fn append_between(dst: &Buf >> _, src: !Buf, start: Sz, stop: Sz):<1> void = let
    val () = buf_index_borrow(src)
    val () = append_window(dst, src, start, stop)
in
    buf_unindex_borrow(src)
end

(* The bytes of src from start to its end; a start at or past the end appends nothing. *)
fn append_from(dst: &Buf >> _, src: !Buf, start: Sz):<1> void =
    append_between(dst, src, start, buf_len(src))

fn append_text(dst: &Buf >> _, s: string):<1> void = buf_push_cstr(dst, s)

fn lead_slash(b: !Buf):<> [r:nat | r <= 1] int(r) = if buf_byte_is(b, 0, CHAR_SLASH) then 1 else 0

(* Byte after the last '/'; the scan's typed range is ~1 (no slash) or an index, and no slash starts at 0. *)
fn last_slash(b: !Buf):<> Sz = let
    val n = buf_len(b)
    val r = buf_rfind_byte(b, 0, n, CHAR_SLASH)
in
    if r < 0 then 0 else r + 1
end

fn exists(path: &Buf >> _):<1> bool = path_exists(cstring(path))

(* ---- joins ---- *)
fn join(dst: &Buf >> _, dir: !Buf, rel: !Buf):<1> void = let
    val () = buf_clear(dst)
    val () =
        if buf_len(dir) > 0 then
            append_from(dst, dir, 0)
        else
            buf_push(dst, CHAR_DOT)
    val () = buf_push(dst, CHAR_SLASH)
in
    append_from(dst, rel, lead_slash(rel))
end

(* ---- directory entry names: an indexed BufN(NAME_BYTES), every read proven ---- *)
(* Bytes before the terminator dir_next wrote (or the capacity). *)
fun entry_length{i:nat | i <= NAME_BYTES} .<NAME_BYTES-i>. (
    name: !BufN(NAME_BYTES),
    i: int(i)
):<1> EntryLength =
    if i < NAME_BYTES then (
        if bufn_get(name, i) = 0 then
            i
        else
            entry_length(name, i + 1)
    ) else
        i

fun append_entry{i,k:nat | i <= k; k <= NAME_BYTES} .<k-i>. (
    dst: &Buf >> _,
    name: !BufN(NAME_BYTES),
    i: int(i),
    k: int(k)
):<1> void =
    if i < k then let
        val () = buf_push(dst, bufn_get(name, i))
    in
        append_entry(dst, name, i + 1, k)
    end else
        ()

fn join_name(dst: &Buf >> _, dir: !Buf, name: !BufN(NAME_BYTES), length: EntryLength):<1> void = let
    val () = buf_clear(dst)
    val () = append_from(dst, dir, 0)
    val () = buf_push(dst, CHAR_SLASH)
in
    append_entry(dst, name, 0, length)
end

(* ---- case-insensitive name match (ASCII), target or target + ".md" ---- *)
typedef Peeked = [v:int | ~1 <= v; v < 256] int(v)

fn lower(c: Peeked):<> Peeked =
    if c < 65 then
        c
    else if c <= 90 then
        c + 32
    else
        c

fun same_prefix{i,k:nat | i <= k; k <= NAME_BYTES} .<k-i>. (
    name: !BufN(NAME_BYTES),
    target: !Buf,
    i: int(i),
    k: int(k)
):<1> bool =
    if i < k then
        lower(bufn_get(name, i)) = lower(buf_peek(target, i))
            andalso same_prefix(name, target, i + 1, k)
    else
        true

(* name[t, t+3) = ".md": the length check t + 3 = length <= NAME_BYTES proves the reads. *)
fn md_suffix{t:nat | t + 3 <= NAME_BYTES}(name: !BufN(NAME_BYTES), t: int(t)):<1> bool =
    bufn_get(name, t) = CHAR_DOT
        andalso lower(bufn_get(name, t + 1)) = 109
        andalso lower(bufn_get(name, t + 2)) = 100

fn name_matches(name: !BufN(NAME_BYTES), length: EntryLength, target: !Buf):<1> bool = let
    val t = buf_len(target)
in
    if t = length then
        same_prefix(name, target, 0, length)
    else if t + MD_SUFFIX_BYTES = length then
        same_prefix(name, target, 0, t) andalso md_suffix(name, t)
    else
        false
end

(* ---- one directory: entries, then remembered subdirectories ---- *)
fn remember(subs: &Buf >> _, dir: !Buf, name: !BufN(NAME_BYTES), length: EntryLength):<1> void = let
    val () = append_from(subs, dir, 0)
    val () = buf_push(subs, CHAR_SLASH)
    val () = append_entry(subs, name, 0, length)
in
    buf_push(subs, 0)
end

(* What the listing says an entry is; a kind it does not report is not taken for a directory. *)
datatype ScanKind =
    | ScanSub
    | ScanOther

(* The remembered count after one more entry. *)
fn keep_subdir{c:nat | c < VAULT_SEARCH_ENTRIES}(
    kind: ScanKind,
    count: int(c),
    subs: &Buf >> _,
    dir: !Buf,
    name: !BufN(NAME_BYTES),
    length: EntryLength
):<1> [k:nat | c <= k; k <= c + 1] int(k) =
    case+ kind of
    | ScanSub() => let
            val () = remember(subs, dir, name, length)
        in
            count + 1
        end
    | ScanOther() => count

fn hidden(name: !BufN(NAME_BYTES)):<1> bool = bufn_get(name, 0) = CHAR_DOT

(* A directory was not listed, or not to its end, or lies too deep: the first one's reason stays. *)
fn search_cut(cut: &VaultSearch >> _, e: IngressError):<1> void =
    case+ cut of
    | ~VaultSearchWhole() => cut := VaultSearchCut(e)
    | VaultSearchCut(_) => ()
    | VaultSearchUntold(_) => ()

(* The end of one directory read: a match was found, or the count of subdirectories remembered. *)
datavtype Scanned =
    | Matched
    | Unmatched of Remembered

(* The listing was read up to the limit: one more entry, and what follows it, is not searched. *)
fn scan_ends(dp: ptr, name: !BufN(NAME_BYTES), cut: &VaultSearch >> _):<1> void =
    case+ dir_next_entry(dp, name, NAME_BYTES) of
    | ~DirNextEnd() => ()
    | ~DirNextFailed(e) => search_cut(cut, e)
    | ~DirNextSub() => search_cut(cut, IngressTooLarge())
    | ~DirNextFile() => search_cut(cut, IngressTooLarge())
    | ~DirNextUnknown() => search_cut(cut, IngressTooLarge())

(* The entries are one loop (fnx): a directory of any size is read in the same stack. *)
fnx scan_entries{f,c:nat | f + c <= VAULT_SEARCH_ENTRIES} .<f,0>. (
    left: int f,
    dp: ptr,
    dir: !Buf,
    target: !Buf,
    name: !BufN(NAME_BYTES),
    subs: &Buf >> _,
    count: int(c),
    found: &Buf >> _,
    cut: &VaultSearch >> _
):<1> Scanned =
    if left = 0 then let
        val () = scan_ends(dp, name, cut)
    in
        Unmatched(count)
    end else
        case+ dir_next_entry(dp, name, NAME_BYTES) of
        | ~DirNextEnd() => Unmatched(count)
        | ~DirNextFailed(e) => let
                val () = search_cut(cut, e)
            in
                Unmatched(count)
            end
        | ~DirNextSub() =>
            scan_met(left - 1, dp, dir, target, name, ScanSub(), subs, count, found, cut)
        | ~DirNextFile() =>
            scan_met(left - 1, dp, dir, target, name, ScanOther(), subs, count, found, cut)
        | ~DirNextUnknown() =>
            scan_met(left - 1, dp, dir, target, name, ScanOther(), subs, count, found, cut)

(* The entry in name, then the left entries that may follow it. *)
and scan_met{f,c:nat | f + c + 1 <= VAULT_SEARCH_ENTRIES} .<f,1>. (
    left: int f,
    dp: ptr,
    dir: !Buf,
    target: !Buf,
    name: !BufN(NAME_BYTES),
    kind: ScanKind,
    subs: &Buf >> _,
    count: int(c),
    found: &Buf >> _,
    cut: &VaultSearch >> _
):<1> Scanned = let
    val length = entry_length(name, 0)
in
    if hidden(name) then
        scan_entries(left, dp, dir, target, name, subs, count, found, cut)
    else if name_matches(name, length, target) then let
        val () = join_name(found, dir, name, length)
    in
        Matched()
    end else let
        val kept = keep_subdir(kind, count, subs, dir, name, length)
    in
        scan_entries(left, dp, dir, target, name, subs, kept, found, cut)
    end
end

fn scan_dir(
    dir: &Buf >> _,
    target: !Buf,
    subs: &Buf >> _,
    found: &Buf >> _,
    cut: &VaultSearch >> _
):<1> Scanned = let
    var dp: ptr?
in
    case+ open_dir(cstring(dir), dp) of
    | ~DirIsAbsent() => Unmatched(0)
    | ~DirNotOpened(e) => let
            val () = search_cut(cut, e)
        in
            Unmatched(0)
        end
    | ~DirIsOpen() => let
            val name = bufn_make(NAME_BYTES)
            val scanned =
                scan_entries(VAULT_SEARCH_ENTRIES, dp, dir, target, name, subs, 0, found, cut)
            val () = dir_close(dp)
            val () = bufn_free(name)
        in
            scanned
        end
end

(* ---- depth-bounded search (levels left = d; subdirectories left = k) ---- *)
(* The next remembered path (the bytes from at up to the NUL that ends it) into dst, and where
   the one after it starts. A start at or past the end of the bytes takes nothing. *)
fn take_path(subs: !Buf, at: Sz, dst: &Buf >> _):<1> Sz = let
    val () = buf_clear(dst)
    val n = buf_len(subs)
    val r = buf_find_byte(subs, at, n, 0)
in
    if r < 0 then let
        val () = append_between(dst, subs, at, n)
    in
        n
    end else let
        val () = append_between(dst, subs, at, r)
    in
        r + 1
    end
end

fun search_dir{d:nat} .<d,1>. (
    depth: int d,
    dir: &Buf >> _,
    target: !Buf,
    found: &Buf >> _,
    cut: &VaultSearch >> _
):<1> bool =
    if depth = 0 then let
        val () = search_cut(cut, IngressTooLarge())
    in
        false
    end else let
        var subs = buf_make(NAME_BYTES)
        val scanned = scan_dir(dir, target, subs, found, cut)
        val hit = search_after(depth, scanned, subs, target, found, cut)
        val () = buf_free(subs)
    in
        hit
    end
(* A match ends the search; otherwise the remembered subdirectories are searched one level down. *)
and search_after{d:pos} .<d,0>. (
    depth: int d,
    scanned: Scanned,
    subs: !Buf,
    target: !Buf,
    found: &Buf >> _,
    cut: &VaultSearch >> _
):<1> bool =
    case+ scanned of
    | ~Matched() => true
    | ~Unmatched(pending) => search_subs(depth - 1, pending, subs, 0, target, found, cut)
and search_subs{d,k:nat} .<d,k+2>. (
    depth: int d,
    left: int k,
    subs: !Buf,
    at: Sz,
    target: !Buf,
    found: &Buf >> _,
    cut: &VaultSearch >> _
):<1> bool =
    if left = 0 then
        false
    else let
        var sub = buf_make(NAME_BYTES)
        val next = take_path(subs, at, sub)
        val hit = search_dir(depth, sub, target, found, cut)
        val () = buf_free(sub)
    in
        if hit then
            true
        else
            search_subs(depth, left - 1, subs, next, target, found, cut)
    end

(* ---- public ---- *)
fn base_name(rel: !Buf, dst: &Buf >> _):<1> void = let
    val () = buf_clear(dst)
in
    append_from(dst, rel, last_slash(rel))
end

fn try_md(dst: &Buf >> _):<1> bool = let
    val n = buf_len(dst)
    val () = append_text(dst, ".md")
in
    if exists(dst) then
        true
    else let
        val () = buf_truncate(dst, n)
    in
        false
    end
end

fn in_vault(vault: !Buf, rel: !Buf, dst: &Buf >> _):<1> bool = let
    val () = join(dst, vault, rel)
in
    if exists(dst) then true else try_md(dst)
end

(* An empty target name is never searched for. *)
fn search_named(root: &Buf >> _, target: !Buf, found: &Buf >> _, cut: &VaultSearch >> _):<1> bool =
    if buf_len(target) = 0 then
        false
    else
        search_dir(VAULT_SEARCH_DEPTH + 1, root, target, found, cut)

fn search_vault(vault: !Buf, rel: !Buf, dst: &Buf >> _, cut: &VaultSearch >> _):<1> bool = let
    var target = buf_make(NAME_BYTES)
    val () = base_name(rel, target)
    var root = buf_make(NAME_BYTES)
    val () = append_from(root, vault, 0)
    val hit = search_named(root, target, dst, cut)
    val () = buf_free(target)
    val () = buf_free(root)
in
    hit
end

fn copy_rel(rel: !Buf, dst: &Buf >> _):<1> bool = let
    val () = buf_clear(dst)
    val () = append_from(dst, rel, 0)
in
    exists(dst)
end

(* ---- what a link may name ---- *)
(* How deep below the vault the path is after the component [start, stop) of rel, from
   depth before it (a depth never passes the component's start); ~1 when that component
   leaves the vault or is a hidden name. *)
fn component_depth{d,s,e:nat | d <= s; s <= e; e <= SZ_MAX}(
    rel: !Buf,
    start: int(s),
    stop: int(e),
    depth: int(d)
):<> [r:int | ~1 <= r; r <= e] int(r) = let
    val length = stop - start
in
    if length = 0 then
        depth
    else if not(buf_byte_is(rel, start, CHAR_DOT)) then
        depth + 1
    else if length = 1 then
        depth
    else if length = 2 andalso buf_byte_is(rel, start + 1, CHAR_DOT) then (
        (* "..": one level up, and ~1 from the root *)
        if depth = 0 then ~1 else depth - 1
    ) else
        ~1
end

(* The n bytes of rel from i on are checked a component at a time; start is where the
   current one began and depth how far below the vault it started. *)
fun stays_inside{n,i,s,d:nat | d <= s; s <= i; i <= n; n <= SZ_MAX} .<n-i>. (
    rel: !Buf,
    n: int(n),
    i: int(i),
    start: int(s),
    depth: int(d)
):<> bool =
    if i = n then
        component_depth(rel, start, i, depth) >= 0
    else if buf_byte_is(rel, i, CHAR_SLASH) then let
        val below = component_depth(rel, start, i, depth)
    in
        if below < 0 then
            false
        else
            stays_inside(rel, n, i + 1, i + 1, below)
    end else
        stays_inside(rel, n, i + 1, start, depth)

fn link_allowed(rel: !Buf):<> bool = let
    val n = buf_len(rel)
in
    stays_inside(rel, n, 0, 0, 0)
end

(* The first n bytes of rel are those of vault. *)
fun same_start{k,i:nat | i + k <= SZ_MAX} .<k>. (
    left: int(k),
    rel: !Buf,
    vault: !Buf,
    i: int(i)
):<1> bool =
    if left = 0 then
        true
    else if buf_peek(rel, i) = buf_peek(vault, i) then
        same_start(left - 1, rel, vault, i + 1)
    else
        false

(* The vault's path without a trailing '/'. *)
fn root_length(vault: !Buf):<> Sz = let
    val n = buf_len(vault)
in
    if n > 1 then (
        if buf_byte_is(vault, n - 1, CHAR_SLASH) then
            n - 1
        else
            n
    ) else
        n
end

(* rel from the vault's root: a full path below the vault loses the vault's own part. *)
fn link_from_root(vault: !Buf, rel: !Buf):<1> Buf = let
    val root = root_length(vault)
    val length = buf_len(rel)
    val start = (
        if root < length then (
            if buf_byte_is(rel, root, CHAR_SLASH) andalso same_start(root, rel, vault, 0) then
                root + 1
            else
                0
        ) else
            0
    ): Sz
    var link = buf_make(NAME_BYTES)
    val () = append_from(link, rel, start)
in
    link
end

(* No match: the path a new file would get, unless the search was cut. *)
fn resolve_unfound(vault: !Buf, link: !Buf, dst: &Buf >> _, cut: &VaultSearch >> _):<1> void =
    case+ cut of
    | VaultSearchWhole() => join(dst, vault, link)
    | ~VaultSearchCut(e) => let
            val () = buf_clear(dst)
        in
            cut := VaultSearchUntold(e)
        end
    | VaultSearchUntold(_) => buf_clear(dst)

fn resolve_inside(vault: !Buf, link: !Buf, dst: &Buf >> _, cut: &VaultSearch >> _):<1> void =
    if in_vault(vault, link, dst) then
        ()
    else if search_vault(vault, link, dst, cut) then
        ()
    else
        resolve_unfound(vault, link, dst, cut)

implement vault_resolve(vault, rel, dst) = let
    var cut: VaultSearch = VaultSearchWhole()
    val () =
        if buf_len(rel) = 0 then
            buf_clear(dst)
        else if buf_len(vault) = 0 then (
            if copy_rel(rel, dst) then
                ()
            else
                join(dst, vault, rel)
        ) else let
            val link = link_from_root(vault, rel)
            val () =
                if link_allowed(link) then
                    resolve_inside(vault, link, dst, cut)
                else let
                    val () =
                        println!("event=vault_path status=rejected reason=outside_vault_or_hidden")
                in
                    buf_clear(dst)
                end
        in
            buf_free(link)
        end
in
    cut
end

implement vault_media_file(vault, sub, rel, dst) = let
    val () = buf_clear(dst)
    val () = append_from(dst, vault, 0)
    val () = buf_push(dst, CHAR_SLASH)
    val () = append_text(dst, sub)
    val () = append_from(dst, rel, lead_slash(rel))
    val allowed = link_allowed(rel)
in
    buf_len(vault) > 0 andalso allowed andalso exists(dst)
end
