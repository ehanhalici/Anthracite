#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "flag.sats"
staload "foundation/doc_pixel.sats"
staload "data_ast/layout/layout.sats"
staload "search/ix_store.sats"
#include "./../support/test_fill.hats"

#define RECORD_COUNT 17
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
        bufn_set32(b, 0, airlock_int(v))
    else
        ()

fun test_resize_zero(): int = let
    var b: Buf = buf_make(WORD32_BYTES)
    val () = buf_index_var(b)
    val () = put_word0(b, 37)
    val () = buf_unindex_var(b)
    val () = test_fill(b)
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

(* A record of the test as a document coordinate. *)
fn px_doc{v:nat | v <= 1000}(v: int(v)):<> DocPx = g1int2int_int_llint(v)

fun fill_layout{n,i:nat | n + i <= RECORD_COUNT} .<n>. (
    remaining: int(n),
    b: &Layout >> _,
    i: int(i)
): void =
    if remaining > 0 then let
        val () = layout_line_store(b, i, px_doc(i * 3), px_doc(i + 1))
    in
        fill_layout(remaining - 1, b, i + 1)
    end else
        ()

fun check_layout{n,i:nat | n + i <= RECORD_COUNT} .<n>. (
    remaining: int(n),
    b: !Layout,
    i: int(i),
    acc: int
): int =
    if remaining > 0 then let
        val ok =
            layout_record_top(b, i) = px_doc(i * 3)
                andalso layout_record_extent(b, i) = px_doc(i + 1)
    in
        check_layout(remaining - 1, b, i + 1, acc + check(ok))
    end else
        acc

fun dirty_are(b: !Layout, first: int, last: int): bool = let
    val @(f, l) = layout_dirty_lines(b)
in
    ieq(f, first) andalso ieq(l, last)
end

(* A negative line, node, coordinate or version and a dirty range out of order are refused by the
   types of the records, so no probe can state them. *)
fun test_layout_records(): int = let
    var b: Layout = layout_open()
    val () = fill_layout(RECORD_COUNT, b, 0)
    val () = layout_record_store_top(b, RECORD_COUNT + RECORD_COUNT, 91LL)
    val () = layout_record_store_extent(b, RECORD_COUNT + RECORD_COUNT, 23LL)
    val errors = check_layout(RECORD_COUNT, b, 0, 0)
    val node =
        layout_record_top(b, RECORD_COUNT + RECORD_COUNT) = 91LL
            andalso layout_record_extent(b, RECORD_COUNT + RECORD_COUNT) = 23LL
    val clean = dirty_are(b, ~1, ~2)
    val () = layout_cache_keep(b, 7, 11, 91LL, On, 43)
    val cache =
        layout_cache_matches(b, 7, 11, On)
            andalso not(layout_cache_matches(b, 8, 11, On))
            andalso not(layout_cache_matches(b, 7, 11, Off))
            andalso layout_cache_extent(b) = 91LL
            andalso layout_wrap(b) = 43
    val () = layout_mark_dirty(b, 2, 4)
    val () = layout_mark_dirty(b, 1, 3)
    val dirty = dirty_are(b, 1, 4)
    val () = layout_cache_drop(b)
    val dropped = not(layout_cache_matches(b, 7, 11, On)) andalso layout_wrap(b) = 43
    (* A record past the table is told once until a layout is kept again. *)
    val told = layout_refuse(b)
    val again = layout_refuse(b)
    val () = layout_cache_keep(b, 8, 11, 91LL, On, 43)
    val after = layout_refuse(b)
    val once = told andalso not(again) andalso after
    val () = layout_dispose(b)
in
    (errors + (check(node andalso clean andalso cache andalso dirty andalso dropped andalso once)))
end

(* A record id of the test is parsed like any stored id; a miss reads as ~1 (never a stored value here). *)
datatype FileField =
    | FieldPathOffset
    | FieldPathLength

fun file_word{n:nat}{f:int}(files: !IxFilesOf(n), fid: int(f), field: FileField): int =
    case+ ix_file_ix(files, fid) of
    | ~Some_vt(i) => let
            val row = ix_file_row(files, i)
        in
            case+ field of
            | FieldPathOffset() => row.path_offset
            | FieldPathLength() => row.path_length
        end
    | ~None_vt() => ~1

fun index_records_kept{n:nat}(files: !IxFilesOf(n)): bool =
    ieq(ix_file_count(files), 2)
        andalso ieq(file_word(files, 0, FieldPathLength()), 5)
        andalso ieq(file_word(files, 1, FieldPathOffset()), 29)
        andalso ieq(file_word(files, 2, FieldPathOffset()), ~1)

fun size_is{n:nat}{i:nat | i < n}(files: !IxFilesOf(n), fid: int(i), bytes: Nat): bool =
    case+ ix_file_size(files, fid) of
    | ~SizeKnown(k) => ieq(k, bytes)
    | ~SizeUnknown() => false

fun index_sizes_apart(files: !IxFilesOf(2)): bool =
    size_is(files, 0, 7) andalso size_is(files, 1, 61)

fun test_index_records(): int = let
    var files = ix_files_make()
    val first = ix_file_add(files, 3, 5, SizeKnown(7))
    val second = ix_file_add(files, 29, 31, SizeKnown(37))
    val kept = index_records_kept(files)
    val ok = ieq(first, 0) andalso ieq(second, 1) andalso kept
    val size = SizeKnown(61)
    val () = ix_file_set_size(files, 1, size)
    val () = ix_file_size_free(size)
    val isolated = index_sizes_apart(files)
    val () = ix_files_free(files)
in
    check(ok andalso isolated)
end

implement main0() = let
    val before = mem_live()
    val memory = test_word_bytes() + test_resize_zero()
    val records = test_layout_records() + test_index_records()
    val ownership = check(ieq(before, mem_live()))
    val errors = (memory + records) + ownership
    val () = println!("event=core_contracts errors=", errors)
in
    if igt(errors, 0) then exit(1) else ()
end
