#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/nat_ix.hats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "os/vault_path.sats"

#define NAME_BYTES 256
#define MD_SUFFIX_BYTES 3

(* ---- byte strings in Buf (length = buf_len, NUL kept past the end) ---- *)
fun cstring(b: &Buf >> _): string = let val () = buf_terminate(b) in buf_cstr(b) end
fun append_from(dst: &Buf >> _, src: !Buf, start: int): void =
  (* clamp: an offset at or past the end leaves an empty byte window; the window is clipped to the text *)
  buf_append_at(dst, src, start, imax(0, isub(buf_len(src), start)))
fun append_string{k:nat} .<k>. (left: int k, dst: &Buf >> _, s: string, i: int): void =
  if left = 0 then () else let val () = buf_push(dst, c_str_byte(s, i)) in append_string(left - 1, dst, s, iadd(i, 1)) end
fun append_text(dst: &Buf >> _, s: string): void =
  case+ nat_ix(c_strlen(s)) of
  | ~Some_vt(length) => append_string(length, dst, s, 0)
  | ~None_vt() => println!("event=vault_path status=rejected reason=negative_text_length")
fun lead_slash(b: !Buf): int = if buf_byte_is(b, 0, CHAR_SLASH) then 1 else 0
(* Byte after the last '/'; the scan's typed range is ~1 (no slash) or an index, and no slash starts at 0. *)
fun last_slash(b: !Buf): int = let
  val r = buf_rfind_byte(b, 0, airlock_int(buf_len(b)), CHAR_SLASH)
in if r < 0 then 0 else r + 1 end
fun exists(path: &Buf >> _): bool = ieq(fs_exists(cstring(path)), 1)

(* ---- joins ---- *)
fun join(dst: &Buf >> _, dir: !Buf, rel: !Buf): void = let
  val () = buf_clear(dst)
  val () = if igt(buf_len(dir), 0) then append_from(dst, dir, 0) else buf_push(dst, CHAR_DOT)
  val () = buf_push(dst, CHAR_SLASH)
in append_from(dst, rel, lead_slash(rel)) end
(* ---- directory entry names: an indexed BufN(NAME_BYTES), every read proven ---- *)
(* Bytes before the terminator dir_next wrote (or the capacity). *)
fun entry_length{n:nat}{i:nat | i <= n} .<n-i>. (name: !BufN(n), i: int(i)): natLte(n) =
  if i < bufn_capacity(name) then (if ieq(bufn_get(name, i), 0) then i else entry_length(name, i + 1)) else i
fun append_entry{n:nat}{i,k:nat | i <= k; k <= n} .<k-i>. (dst: &Buf >> _, name: !BufN(n), i: int(i), k: int(k)): void =
  if i < k then let val () = buf_push(dst, bufn_get(name, i)) in append_entry(dst, name, i + 1, k) end else ()
fun join_name{n:nat}(dst: &Buf >> _, dir: !Buf, name: !BufN(n), length: natLte(n)): void = let
  val () = buf_clear(dst) val () = append_from(dst, dir, 0) val () = buf_push(dst, CHAR_SLASH)
in append_entry(dst, name, 0, length) end

(* ---- case-insensitive name match (ASCII), target or target + ".md" ---- *)
fun lower(c: int): int = if c >= 65 andalso c <= 90 then iadd(c, 32) else c
fun same_prefix{n:nat}{i,k:nat | i <= k; k <= n} .<k-i>. (name: !BufN(n), target: !Buf, i: int(i), k: int(k)): bool =
  if i < k then ieq(lower(bufn_get(name, i)), lower(buf_peek(target, i))) andalso same_prefix(name, target, i + 1, k)
  else true
(* name[t, t+3) = ".md": the length check t + 3 = length <= n proves the reads. *)
fun md_suffix{n:nat}{t:nat | t + 3 <= n}(name: !BufN(n), t: int(t)): bool =
  ieq(bufn_get(name, t), CHAR_DOT) andalso ieq(lower(bufn_get(name, t + 1)), 109)
  andalso ieq(lower(bufn_get(name, t + 2)), 100)
fun name_matches{n:nat}(name: !BufN(n), length: natLte(n), target: !Buf): bool = let
  val t = airlock_int(buf_len(target))
in if t < 0 then false
  else if t = length then same_prefix(name, target, 0, length)
  else if t + MD_SUFFIX_BYTES = length then same_prefix(name, target, 0, t) andalso md_suffix(name, t)
  else false end

(* ---- one directory: entries, then remembered subdirectories ---- *)
(* First NUL at or after `at`, else the end of the bytes (never before `at`). *)
fun nul_length(b: !Buf, at: int): int = let
  val r = buf_find_byte(b, airlock_int(at), airlock_int(buf_len(b)), 0)
in if r < 0 then imax(at, buf_len(b)) else r end
fun remember{n:nat}(subs: &Buf >> _, dir: !Buf, name: !BufN(n), length: natLte(n)): void = let
  val () = append_from(subs, dir, 0) val () = buf_push(subs, CHAR_SLASH)
  val () = append_entry(subs, name, 0, length)
in buf_push(subs, 0) end
fun keep_subdir{n:nat}(isdir: int, count: &int >> _, subs: &Buf >> _, dir: !Buf, name: !BufN(n), length: natLte(n)): void =
  if ieq(isdir, 1) andalso ilt(count, VAULT_SEARCH_FANOUT) then let
    val () = remember(subs, dir, name, length) in count := iadd(count, 1) end else ()
fun hidden{n:nat}(name: !BufN(n)): bool = if bufn_capacity(name) > 0 then ieq(bufn_get(name, 0), CHAR_DOT) else true
(* One directory is read for at most VAULT_SEARCH_ENTRIES entries (a natural
   counter, not a fuel budget); a larger directory is not searched past that. *)
macdef VAULT_SEARCH_ENTRIES = 1000000
fun scan_entries{f:nat}{n:nat} .<f>. (left: int f, dp: ptr, dir: !Buf, target: !Buf, name: !BufN(n),
  subs: &Buf >> _, count: &int >> _, found: &Buf >> _): bool =
  if left = 0 then false else let
    var isdir: int = 0 val got = dir_next(dp, bufn_ptr(name), bufn_capacity(name), isdir)
  in if ieq(got, 0) then false else let val length = entry_length(name, 0) in
    if hidden(name) then scan_entries(left - 1, dp, dir, target, name, subs, count, found)
    else if name_matches(name, length, target) then let val () = join_name(found, dir, name, length) in true end
    else let val () = keep_subdir(isdir, count, subs, dir, name, length)
      in scan_entries(left - 1, dp, dir, target, name, subs, count, found) end end end
fun scan_dir(dir: &Buf >> _, target: !Buf, subs: &Buf >> _, count: &int >> _, found: &Buf >> _): bool = let
  val dp = dir_open(cstring(dir))
in if ptr_is_null(dp) then false else let
    val name = bufn_make(NAME_BYTES)
    val hit = scan_entries(VAULT_SEARCH_ENTRIES, dp, dir, target, name, subs, count, found)
    val () = dir_close(dp) val () = bufn_free(name)
  in hit end end

(* ---- depth-bounded search (levels left = d; subdirectories left = k) ---- *)
fun take_path(subs: !Buf, at: int, dst: &Buf >> _): int = let
  val () = buf_clear(dst) val stop = nul_length(subs, at)
  (* clamp: the window [at, stop) is empty when stop does not pass at; the byte window is clipped to the text *)
  val () = buf_append_at(dst, subs, at, imax(0, isub(stop, at)))
in iadd(stop, 1) end
fun search_dir{d:nat} .<d,1>. (depth: int d, dir: &Buf >> _, target: !Buf, found: &Buf >> _): bool =
  if depth = 0 then false else let
    var subs = buf_make(NAME_BYTES) var count: int = 0
    val hit = scan_dir(dir, target, subs, count, found)
    val pending = if hit then 0 else count
    val deeper = search_after(depth, nat_ix(pending), subs, target, found)
    val () = buf_free(subs)
  in hit orelse deeper end
(* The remembered-subdirectory count enters indexed code once; a negative one is rejected visibly. *)
and search_after{d:pos} .<d,0>. (depth: int d, pending: Option_vt([k:nat] int(k)), subs: !Buf, target: !Buf, found: &Buf >> _): bool =
  case+ pending of
  | ~Some_vt(remembered) => search_subs(depth - 1, remembered, subs, 0, target, found)
  | ~None_vt() => let val () = println!("event=vault_search status=rejected reason=negative_subdirectory_count")
    in false end
and search_subs{d,k:nat} .<d,k+2>. (depth: int d, left: int k, subs: !Buf, at: int, target: !Buf, found: &Buf >> _): bool =
  if left = 0 then false else let
    var sub = buf_make(NAME_BYTES) val next = take_path(subs, at, sub)
    val hit = search_dir(depth, sub, target, found) val () = buf_free(sub)
  in if hit then true else search_subs(depth, left - 1, subs, next, target, found) end

(* ---- public ---- *)
fun base_name(rel: !Buf, dst: &Buf >> _): void = let
  val () = buf_clear(dst) in append_from(dst, rel, last_slash(rel)) end
fun try_md(dst: &Buf >> _): bool = let val n = buf_len(dst) val () = append_text(dst, ".md") in
  if exists(dst) then true else
    (case+ nat_ix(n) of
    | ~Some_vt(keep) => let val () = buf_truncate(dst, keep) in false end
    | ~None_vt() => let
        val () = println!("event=vault_path status=rejected reason=negative_length")
        val () = buf_clear(dst) in false end) end
fun in_vault(vault: !Buf, rel: !Buf, dst: &Buf >> _): bool = let val () = join(dst, vault, rel) in
  if exists(dst) then true else try_md(dst) end
(* An empty target name is never searched for. *)
fun search_named(root: &Buf >> _, target: !Buf, found: &Buf >> _): bool =
  if buf_len(target) = 0 then false else search_dir(VAULT_SEARCH_DEPTH + 1, root, target, found)
fun search_vault(vault: !Buf, rel: !Buf, dst: &Buf >> _): bool = let
  var target = buf_make(NAME_BYTES) val () = base_name(rel, target)
  var root = buf_make(NAME_BYTES) val () = append_from(root, vault, 0)
  val hit = search_named(root, target, dst)
  val () = buf_free(target) val () = buf_free(root)
in hit end
fun copy_rel(rel: !Buf, dst: &Buf >> _): bool = let
  val () = buf_clear(dst) val () = append_from(dst, rel, 0) in exists(dst) end
implement vault_resolve(vault, rel, dst) =
  if ieq(buf_len(rel), 0) then buf_clear(dst)
  else if copy_rel(rel, dst) then ()
  else if igt(buf_len(vault), 0) andalso in_vault(vault, rel, dst) then ()
  else if igt(buf_len(vault), 0) andalso search_vault(vault, rel, dst) then ()
  else join(dst, vault, rel)
implement vault_media_file(vault, sub, rel, dst) = let
  val () = buf_clear(dst) val () = append_from(dst, vault, 0) val () = buf_push(dst, CHAR_SLASH)
  val () = append_text(dst, sub) val () = append_from(dst, rel, lead_slash(rel))
in igt(buf_len(vault), 0) andalso exists(dst) end
