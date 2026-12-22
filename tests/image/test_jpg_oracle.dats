#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "support/test_decoded.hats"
#include "support/test_errors.hats"

staload "mem.sats"
staload "os/fs_buf.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"

macdef JPEG_TEST_RGBA_CHANNELS = 4

staload "./jpg_oracle_airlock.sats"

fun compare_pixels{c,t,i:nat | i <= t} .<t-i>. (
    ats_px: !BufN(c),
    c_px: ptr,
    total_bytes: int(t),
    i: int(i),
    diffs: Nat
): Nat =
    if i >= total_bytes then
        diffs
    else if i < bufn_capacity(ats_px) then let
        val b_ats = bufn_get(ats_px, i)
        val b_c = oracle_c_byte_at(c_px, i)
        val d = test_miss(not(b_ats <> b_c))
    in
        compare_pixels(ats_px, c_px, total_bytes, i + 1, diffs + d)
    end else
        diffs + 1

fun compare_decoded_output{c:nat}(
    px_ats: !BufN(c),
    px_c: ptr,
    wa: int,
    ha: int,
    wc: int,
    hc: int
): Nat = let
    val dimensions_ok = ieq(wa, wc) andalso ieq(ha, hc) andalso igt(wa, 0) andalso igt(ha, 0)
    val total_bytes = (wa * ha) * JPEG_TEST_RGBA_CHANNELS
    val storage_ok =
        ieq(bufn_len(px_ats), total_bytes) andalso ige(bufn_capacity(px_ats), total_bytes)
in
    if not(dimensions_ok) orelse not(storage_ok) orelse oracle_c_is_null(px_c) <> 0 then let
        val () = println!(
            "event=jpeg_oracle status=invalid_output ats=",
            wa,
            "x",
            ha,
            " c=",
            wc,
            "x",
            hc,
            " len=",
            bufn_len(px_ats)
        )
    in
        1
    end else let
        val diffs =
            (let
                val t = airlock_int(total_bytes)
            in
                if t >= 0 then
                    compare_pixels(px_ats, px_c, t, 0, 0)
                else
                    1
            end): Nat
        val () =
            if diffs > 0 then
                println!("event=jpeg_oracle differing_bytes=", diffs)
            else
                ()
    in
        test_miss(not(diffs > 0))
    end
end

fun run_oracle_comparison(src: !Buf): Nat = let
    val live_start = mem_live()
    var w_ats: int = 0
    and h_ats: int = 0
    val px_ats = decode_jpg(src, w_ats, h_ats)
    var w_c: int = 0
    and h_c: int = 0
    val px_c = oracle_c_decode(buf_ptr(src), buf_len(src), w_c, h_c)
    val indexed = buf_index_open(px_ats)
    val error: Nat = compare_decoded_output(indexed, px_c, w_ats, h_ats, w_c, h_c)
    val () = bufn_free(indexed)
    val () = oracle_c_free(px_c)
in
    test_miss(not(error > 0 orelse live_start <> mem_live()))
end

fun test_baseline_fixture(): Nat = let
    val src = make_jpg()
    val err = run_oracle_comparison(src)
    val () = buf_free(src)
in
    err
end

fun read_fixture_file(path: string): Buf = let
    val sz = file_size(path)
in
    if sz <= 0 then
        buf_make(4)
    else let
        val fd = fs_open_file(path)
    in
        if fd < 0 then
            buf_make(4)
        else let
            val room = bufn_make(sz)
            val n = fs_read_buf(fd, room, sz)
            val b = buf_index_close(room)
            val () = fs_close(fd)
            val ok = buf_set_len_checked(b, n)
        in
            if ok then
                b
            else let
                val () = buf_free(b)
            in
                buf_make(4)
            end
        end
    end
end

fun load_progressive_buf(): Buf = let
    val sz1 = fs_size("tests/fixtures/progressive.jpg")
in
    if sz1 > 0 then
        read_fixture_file("tests/fixtures/progressive.jpg")
    else
        read_fixture_file("../tests/fixtures/progressive.jpg")
end

fun test_progressive_fixture(): Nat = let
    val src = load_progressive_buf()
in
    if buf_len(src) < 100 then let
        val () = buf_free(src)
    in
        1
    end else let
        val err = run_oracle_comparison(src)
        val () = buf_free(src)
    in
        err
    end
end

fun test_rejected_input(src: !Buf): Nat = let
    val live_start = mem_live()
    var width: int = 123
    and height: int = 456
    val pixels = decode_jpg(src, width, height)
    val rejected = ieq(width, 0) andalso ieq(height, 0) andalso ieq(buf_len(pixels), 0)
    val () = buf_free(pixels)
in
    test_miss(rejected andalso ieq(live_start, mem_live()))
end

fun test_fixture_path(path: string, reject: bool): Nat = let
    val src = read_fixture_file(path)
    val errors = (
        if buf_len(src) <= 0 then
            1
        else (
            if reject then
                test_rejected_input(src)
            else
                run_oracle_comparison(src)
        )
    ): Nat
    val () = buf_free(src)
    val () = oracle_c_print_fixture(path, errors)
in
    errors
end

fun test_default_fixtures(): Nat = let
    val err1 = test_baseline_fixture()
    val () = oracle_c_print_result("oracle_baseline_match", if ieq(err1, 0) then 1 else 0)
    val err2 = test_progressive_fixture()
    val () = oracle_c_print_result("oracle_progressive_match", if ieq(err2, 0) then 1 else 0)
in
    err1 + err2
end

implement main0(argc, argv) = let
    val errors = (
        if argc = 1 then
            test_default_fixtures()
        else if argc = 2 then
            test_fixture_path(argv[1], false)
        else if argc = 3 then (
            if argv[1] = "reject" then
                test_fixture_path(argv[2], true)
            else
                1
        ) else
            1
    ): Nat
in
    if igt(errors, 0) then exit(1) else exit(0)
end
