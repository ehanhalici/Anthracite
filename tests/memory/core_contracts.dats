#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_ast/layout/layout.sats"
staload "search/ix_store.sats"

macdef RECORD_COUNT = 17
macdef TEST_CAPACITY_BYTES = 256

fun check(ok: bool): int = if ok then 0 else 1

(* Probe map: the former probes of the dynamic accessors buf_set32 / buf_get / buf_get32 are now
   probes of the indexed BufN API, whose indices are proven by the type checker:
   - byte order of a stored word:      bufn_set32 then bufn_get (first and last byte of the word);
   - signed word round trip:           bufn_set32(~1) then bufn_get32;
   - growth keeps the stored word:     buf_index_var / buf_unindex_var around buf_ensure;
   - buf_zero clears the stored word:  bufn_get32 after buf_zero, and length 0. *)
fun word0{n:nat}(b: !BufN(n)): int =
    if bufn_capacity(b) >= 4 then
        bufn_get32(b, 0)
    else
        ~1

fun test_word_bytes(): int = let
    val b = bufn_make(WORD32_BYTES)
    val () = bufn_set32(b, 0, 16909060) (* 0x01020304, independent byte-order oracle. *)
    val bytes =
        ieq(bufn_get(b, 0), 4)
            andalso ieq(bufn_get(b, 1), 3)
            andalso ieq(bufn_get(b, 2), 2)
            andalso ieq(bufn_get(b, 3), 1)
    val () = bufn_set32(b, 0, ~1)
    val signed = ieq(bufn_get32(b, 0), ~1)
    val () = bufn_free(b)
in
    check(bytes andalso signed)
end

fun put_word0{n:nat}(b: !BufN(n), v: int): void =
    if bufn_capacity(b) >= 4 then
        bufn_set32(b, 0, v)
    else
        ()

fun test_resize_zero(): int = let
    var b: Buf = buf_make(WORD32_BYTES)
    val () = buf_index_var(b)
    val () = put_word0(b, 37)
    val () = buf_unindex_var(b)
    val () = buf_fill(b)
    val () = buf_ensure(b, TEST_CAPACITY_BYTES)
    val () = buf_index_var(b)
    val stored = word0(b)
    val () = buf_unindex_var(b)
    val kept = ieq(stored, 37) andalso ieq(buf_len(b), WORD32_BYTES)
    val () = buf_zero(b)
    val () = buf_index_var(b)
    val cleared = word0(b)
    val () = buf_unindex_var(b)
    val reset = ieq(buf_len(b), 0) andalso ieq(cleared, 0)
    val () = buf_extend(b, WORD32_BYTES)
    val () = buf_free(b)
in
    check(kept andalso reset)
end

fun fill_layout{n:nat} .<n>. (remaining: int(n), b: &Buf >> _, i: int): void =
    if remaining > 0 then let
        val () = buf_ensure(b, layout_line_need(i))
        val () = layout_line_put(b, i, imul(i, 3), iadd(i, 1), RECORD_COUNT)
    in
        fill_layout(remaining - 1, b, iadd(i, 1))
    end else
        ()

fun check_layout{n:nat} .<n>. (remaining: int(n), b: &Buf >> _, i: int, acc: int): int =
    if remaining > 0 then let
        val ok =
            ieq(layout_line_y(b, i, RECORD_COUNT), imul(i, 3))
                andalso ieq(layout_line_step(b, i, RECORD_COUNT), iadd(i, 1))
    in
        check_layout(remaining - 1, b, iadd(i, 1), iadd(acc, check(ok)))
    end else
        acc

fun test_layout_records(): int = let
    var b: Buf = layout_open()
    val () = fill_layout(RECORD_COUNT, b, 0)
    val () = buf_ensure(b, layout_node_need(RECORD_COUNT, RECORD_COUNT))
    val () = layout_node_put_y(b, RECORD_COUNT, 91, RECORD_COUNT)
    val () = layout_node_put_height(b, RECORD_COUNT, 23, RECORD_COUNT)
    val errors = check_layout(RECORD_COUNT, b, 0, 0)
    val node =
        ieq(layout_node_y(b, RECORD_COUNT, RECORD_COUNT), 91)
            andalso ieq(layout_node_height(b, RECORD_COUNT, RECORD_COUNT), 23)
    val () = layout_cache_store(b, 7, 11, 91, 1, 43)
    val cache =
        layout_cache_matches(b, 7, 11, 1)
            andalso not(layout_cache_matches(b, 8, 11, 1))
            andalso ieq(layout_cache_height(b), 91)
            andalso ieq(layout_wrap(b), 43)
    (* Negative inputs are rejected visibly (log line) and leave every stored value as it was. *)
    val () = layout_line_put(b, ~1, 5, 5, RECORD_COUNT)
    val () = layout_line_put(b, 1, ~7, 2, RECORD_COUNT)
    val () = layout_node_put_height(b, RECORD_COUNT, ~4, RECORD_COUNT)
    val () = layout_node_put_y(b, ~2, 5, RECORD_COUNT)
    val () = layout_cache_store(b, 9, 9, ~5, 1, 43)
    val () = layout_mark_dirty(b, ~3, 2)
    val () = layout_mark_dirty(b, 5, 2)
    val rejected =
        ieq(layout_line_y(b, 1, RECORD_COUNT), 3)
            andalso ieq(layout_line_step(b, 1, RECORD_COUNT), 2)
            andalso ieq(layout_node_height(b, RECORD_COUNT, RECORD_COUNT), 23)
            andalso ieq(layout_cache_height(b), 91)
            andalso layout_cache_matches(b, 7, 11, 1)
            andalso ieq(layout_dirty_first(b), ~1)
            andalso ieq(layout_dirty_last(b), ~2)
            andalso ieq(layout_line_need(~1), 0)
            andalso ieq(layout_node_need(~1, RECORD_COUNT), 0)
    val () = layout_mark_dirty(b, 2, 4)
    val () = layout_mark_dirty(b, 1, 3)
    val dirty = ieq(layout_dirty_first(b), 1) andalso ieq(layout_dirty_last(b), 4)
    val () = layout_dispose(b)
in
    (errors + (check(node andalso cache andalso rejected andalso dirty)))
end

(* A record id of the test is parsed like any stored id; a miss reads as ~1 (never a stored value here). *)
fun file_word{n:nat}(files: !IxFilesOf(n), fid: int, field: natLt(8)): int =
    case+ ix_file_ix(files, fid) of
    | ~Some_vt(i) => ix_file_get(files, i, field)
    | ~None_vt() => ~1

fun test_index_records(): int = let
    var files: IxFiles = ix_files_make()
    val first = ix_file_add(files, 3, 5, 7, 11, 13, 17, 19, 23)
    val second = ix_file_add(files, 29, 31, 37, 41, 43, 47, 53, 59)
    val ok =
        ieq(first, 0)
            andalso ieq(second, 1)
            andalso ieq(ix_file_count(files), 2)
            andalso ieq(file_word(files, 0, IX_F_SYMCOUNT), 23)
            andalso ieq(file_word(files, 1, IX_F_PATHOFF), 29)
            andalso ieq(file_word(files, 2, IX_F_PATHOFF), ~1)
    val () = (
        case+ ix_file_ix(files, 1) of
        | ~Some_vt(i) => ix_file_set(files, i, IX_F_STATE, 61)
        | ~None_vt() => ()
    )
    val isolated =
        ieq(file_word(files, 0, IX_F_STATE), 13) andalso ieq(file_word(files, 1, IX_F_STATE), 61)
    val () = ix_files_free(files)
in
    check(ok andalso isolated)
end

fun bloom_bytes{n:nat} .<n>. (remaining: int(n), b: &Buf >> _, i: int, acc: int): int =
    if remaining > 0 then let
        val stored = ix_bloom_set_trigram(b, 0, i, CHAR_LOWER_A, CHAR_LOWER_Z)
        val hit = ix_bloom_test_trigram(b, 0, i, CHAR_LOWER_A, CHAR_LOWER_Z)
        val other = ix_bloom_test_trigram(b, 1, i, CHAR_LOWER_A, CHAR_LOWER_Z)
        (* A file the filter holds no bytes for is never excluded. *)
        val absent = ix_bloom_test_trigram(b, 2, i, CHAR_LOWER_A, CHAR_LOWER_Z)
        val unstored = ix_bloom_set_trigram(b, 2, i, CHAR_LOWER_A, CHAR_LOWER_Z)
    in
        bloom_bytes(
            remaining - 1,
            b,
            iadd(i, 1),
            iadd(
                acc,
                check(stored andalso hit andalso not(other) andalso absent andalso not(unstored))
            )
        )
    end else
        acc

fun test_bloom(): int = let
    var b: Buf = buf_make(1)
    val () = ix_bloom_ensure(b, 2)
    val errors = bloom_bytes(256, b, 0, 0)
    val () = buf_free(b)
in
    errors
end

implement main0() = let
    val before = mem_live()
    val memory = iadd(test_word_bytes(), test_resize_zero())
    val records = iadd(test_layout_records(), test_index_records())
    val bloom = test_bloom()
    val ownership = check(ieq(before, mem_live()))
    val errors = iadd(iadd(memory, records), iadd(bloom, ownership))
    val () = println!("event=core_contracts errors=", errors)
in
    if igt(errors, 0) then exit(1) else ()
end
