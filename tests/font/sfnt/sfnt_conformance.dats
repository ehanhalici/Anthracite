#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/files.sats"
staload "os/cstr.sats"
staload "effect/need.sats"
staload "data_font/sfnt/sfnt.sats"
staload "font/resources/font_fixture.sats"
#include "./../../support/test_fill.hats"

fun rejects(b: &Buf): Nat =
    case+ sfnt_parse(b) of
    | ~InvalidSfnt(error) => 0
    | ~ValidSfnt(info, loca) => let
            val () = sfnt_loca_free(loca)
        in
            1
        end

fun mapping(b: &Buf, supplementary: int): Nat =
    case+ sfnt_parse(b) of
    | ~InvalidSfnt(error) => 1
    | ~ValidSfnt(info, loca) => let
            val () = sfnt_loca_free(loca)
            val m = sfnt_metrics(b, info, 1)
            val tail = sfnt_metrics(b, info, 2)
            val ok =
                ieq(sfnt_map(b, info, 65), 1)
                    andalso ieq(sfnt_map(b, info, 128512), supplementary)
                    andalso ieq(sfnt_map(b, info, 66), 0)
                    andalso ieq(sfnt_map(b, info, UNICODE_SURROGATE_START), 0)
                    andalso ieq(m.advance, 0)
                    andalso ieq(m.bearing, ~20)
                    andalso ieq(tail.advance, 0)
                    andalso ieq(tail.bearing, 30)
        in
            if ok then 0 else 1
        end

fun valid_maps(): Nat = let
    var f4 = fixture_font(Fixture4())
    var f12 = fixture_font(Fixture12())
    val errors = mapping(f4, 0) + mapping(f12, 2)
    val () = buf_free(f4)
    val () = buf_free(f12)
in
    errors
end

fun invalid_word(map: FixtureMap, at: int, value: int): Nat = let
    var b = fixture_font(map)
    val () = fixture_put16(b, at, value)
    val result: Nat = rejects(b)
    val () = buf_free(b)
in
    result
end

fun invalid_dword(map: FixtureMap, at: int, value: int): Nat = let
    var b = fixture_font(map)
    val () = fixture_put32(b, at, value)
    val result: Nat = rejects(b)
    val () = buf_free(b)
in
    result
end

fun invalid_cases(): Nat =
    invalid_dword(Fixture4(), 20, 2147483644)
        + invalid_dword(Fixture4(), 40, 10)
        + invalid_dword(Fixture4(), 24, SIGNED_INT_MAX_VALUE)
        + invalid_dword(Fixture4(), 28, 1668112752)
        + invalid_word(Fixture4(), 206, 0)
        + invalid_word(Fixture4(), 278, 4)
        + invalid_word(Fixture4(), 238, 2)
        + invalid_word(Fixture4(), 298, 2)
        + invalid_word(Fixture4(), 142, 3)
        + invalid_word(Fixture4(), 164, 65534)
        + invalid_word(Fixture4(), 160, 65500)
        + invalid_word(Fixture4(), 130, 0)
        + invalid_dword(Fixture12(), 148, SIGNED_INT_MAX_VALUE)
        + invalid_dword(Fixture12(), 168, 1114112)
        + invalid_dword(Fixture12(), 172, 3)
        + invalid_dword(Fixture12(), 164, 65)

(* A glyph id outside 0..glyphs-1 (from a corrupt cmap) reads as an empty glyph, never aborts. *)
fun bad_glyph_ids(): Nat = let
    var b = fixture_font(Fixture4())
in
    case+ sfnt_parse(b) of
    | ~InvalidSfnt(error) => let
            val () = buf_free(b)
        in
            1
        end
    | ~ValidSfnt(info, loca) => let
            val () = sfnt_loca_free(loca)
            val low = sfnt_metrics(b, info, ~1)
            val high = sfnt_metrics(b, info, info.glyphs)
            val huge = sfnt_metrics(b, info, SIGNED_INT_MAX_VALUE)
            val ok =
                ieq(low.advance, 0)
                    andalso ieq(low.bearing, 0)
                    andalso ieq(high.advance, 0)
                    andalso ieq(high.bearing, 0)
                    andalso ieq(huge.advance, 0)
                    andalso ieq(huge.bearing, 0)
            val () = buf_free(b)
        in
            if ok then 0 else 1
        end
end

fun truncated{n:nat} .<n>. (n: int(n), b: &Buf, length: int, errors: Nat): Nat =
    if n = 0 then
        errors
    else let
        val sized = buf_set_len_checked(b, airlock_int(length))
        val failed = (if sized then rejects(b) else 1): Nat
    in
        truncated(n - 1, b, length + 1, errors + failed)
    end

fun truncation_cases(): Nat = let
    var b = fixture_font(Fixture12())
    val result: Nat = truncated(332, b, 0, 0)
    val () = buf_free(b)
in
    result
end

fun range_mapping(): Nat = let
    var b = fixture_font(Fixture4())
    val () = fixture_put16(b, 138, 34)
    val () = fixture_put16(b, 160, 0)
    val () = fixture_put16(b, 164, 4)
    val () = fixture_put16(b, 168, 1)
    val result: Nat = mapping(b, 0)
    val () = buf_free(b)
in
    result
end

(* The face's bytes and the bytes it is installed with (sfnt_direct_fill_bound, the SfntBind of
   7dd367f2): the same image binds (A maps to glyph 1); an image one byte longer is
   SfntBindImageLengthMismatch and fills the map of the empty face (A maps to 0). The shell's log
   line of the mismatch (core_runtime/font_files note_bind) is printed here as the case sees it. *)
fun bind_name(bind: SfntBind): string =
    case+ bind of
    | SfntBindAccepted() => "accepted"
    | SfntBindImageLengthMismatch() => "image_length_mismatch"

fun bind_case(info: SfntInfo, b: !Buf, accepted: bool, glyph: int): Nat = let
    val map = sfnt_charmap_make()
    val bind = sfnt_direct_fill_bound(map, b, info)
    val got = sfnt_map_direct(map, 65)
    val () = sfnt_charmap_free(map)
    val () = println!("event=sfnt_conformance bind=", bind_name(bind), " glyph_A=", got)
    val kind_ok = (
        case+ bind of
        | SfntBindAccepted() => accepted
        | SfntBindImageLengthMismatch() => not(accepted)
    ): bool
in
    if kind_ok andalso ieq(got, glyph) then 0 else 1
end

fun bind_cases(): Nat = let
    var b = fixture_font(Fixture4())
in
    case+ sfnt_parse(b) of
    | ~InvalidSfnt(error) => let
            val () = buf_free(b)
        in
            1
        end
    | ~ValidSfnt(info, loca) => let
            val () = sfnt_loca_free(loca)
            val same = bind_case(info, b, true, 1)
            var longer = fixture_font(Fixture4())
            val () = buf_push(longer, 0)
            val other = bind_case(info, longer, false, 0)
            val () = buf_free(longer)
            val () = buf_free(b)
        in
            same + other
        end
end

fun missing_source(): Nat =
    case+ sfnt_open_read(text_file_read("")) of
    | ~LoadedSfnt(face) => let
            val () = sfnt_dispose(face)
        in
            1
        end
    | ~RejectedSfnt(error) => (
            case+ error.kind of
            (* the empty path is not there: the reader's reason is IngressMissing *)
            | SfntReadError() => (
                    case+ error.cause of
                    | IngressMissing() => 0
                    | IngressIoFailed() => 1
                    | IngressTooLarge() => 1
                    | IngressBadUtf8() => 1
                    | IngressOutOfRange() => 1
                    | IngressMalformed() => 1
                )
            | SfntDirectoryError() => 1
            | SfntContainerError() => 1
            | SfntOutlineError() => 1
            | SfntMetricsError() => 1
            | SfntCharacterMapError() => 1
            | SfntLocationsError() => 1
        )

(* The big-endian words at p; ~1 for one that is not inside the file. *)
fun fixture_be16(b: !Buf, at: int): int = let
    val p = airlock_int(at)
    val hi = buf_peek(b, p)
    val lo = buf_peek(b, p + 1)
in
    if hi < 0 then
        ~1
    else if lo < 0 then
        ~1
    else
        hi * 256 + lo
end

fun fixture_be32(b: !Buf, at: int): int = let
    val hi = fixture_be16(b, at)
    val lo = fixture_be16(b, at + 2)
in
    if hi < 0 then
        ~1
    else if hi > 32767 then
        ~1
    else if lo < 0 then
        ~1
    else
        hi * 65536 + lo
end

fun shift_ttc_tables{n:nat} .<n>. (rem: int(n), b: !Buf, rec_off: int, delta: int): void =
    if rem = 0 then
        ()
    else let
        val off = fixture_be32(b, rec_off + 8)
        val () = fixture_put32(b, rec_off + 8, off + delta)
    in
        shift_ttc_tables(rem - 1, b, rec_off + 16, delta)
    end

(* The bytes of src copied after the 16 byte header; a destination too small takes nothing. *)
fun copy_indexed{n,m:nat}(dst: !BufN(n), src: !BufN(m)): void = let
    val len = bufn_len(src)
in
    if bufn_capacity(dst) >= len + 16 then
        bufn_copy(dst, 16, src, 0, len)
    else
        ()
end

fun copy_after_header(dst: &Buf >> Buf, src: !Buf): void = let
    val () = buf_index_var(dst)
    val () = buf_index_borrow(src)
    val () = copy_indexed(dst, src)
    val () = buf_unindex_borrow(src)
in
    buf_unindex_var(dst)
end

fun wrap_in_ttc(src: !Buf): Buf = let
    val n = buf_len(src)
    val total = airlock_int(n + 16)
    val nt = airlock_int(fixture_be16(src, 4))
in
    if total >= 0 then (
        if nt >= 0 then let
            var dst = buf_make(airlock_int(n + 16))
            val () = buf_extend(dst, total)
            val () = fixture_put32(dst, 0, 1953784678)
            val () = fixture_put16(dst, 4, 1)
            val () = fixture_put16(dst, 6, 0)
            val () = fixture_put32(dst, 8, 1)
            val () = fixture_put32(dst, 12, 16)
            val () = copy_after_header(dst, src)
            val () = shift_ttc_tables(nt, dst, 28, 16)
        in
            dst
        end else let
            val () = println!("event=test_fixture status=rejected reason=negative_table_count")
        in
            anth_die_box()
        end
    ) else let
        val () = println!("event=test_fixture status=rejected reason=negative_length")
    in
        anth_die_box()
    end
end

fun ttc_cases(): Nat = let
    val base = fixture_font(Fixture4())
    var ttc = wrap_in_ttc(base)
    val ok_good = mapping(ttc, 0)
    val () = fixture_put32(ttc, 8, 0)
    val ok_bad0 = rejects(ttc)
    val () = fixture_put32(ttc, 8, 1)
    val () = fixture_put32(ttc, 12, 8)
    val ok_bad1 = rejects(ttc)
    val () = buf_free(base)
    val () = buf_free(ttc)
in
    ok_good + (ok_bad0 + ok_bad1)
end

(* The raw CFF bytes of the fixture at fixed offsets inside its 400-byte image. *)
fun cff_bytes(b: !BufN(400)): void = let
    val () = bufn_set(b, 108, 1)
    val () = bufn_set(b, 109, 0)
    val () = bufn_set(b, 110, 4)
    val () = bufn_set(b, 111, 1)
    val () = bufn_set(b, 114, 1)
    val () = bufn_set(b, 115, 1)
    val () = bufn_set(b, 116, 2)
    val () = bufn_set(b, 117, 65)
    val () = bufn_set(b, 120, 1)
    val () = bufn_set(b, 121, 1)
    val () = bufn_set(b, 122, 3)
    val () = bufn_set(b, 123, 160)
    val () = bufn_set(b, 124, 17)
    val () = bufn_set(b, 131, 1)
    val () = bufn_set(b, 132, 1)
    val () = bufn_set(b, 133, 2)
    val () = bufn_set(b, 134, 7)
    val () = bufn_set(b, 135, 14)
    val () = bufn_set(b, 136, 239)
    val () = bufn_set(b, 137, 139)
    val () = bufn_set(b, 138, 21)
    val () = bufn_set(b, 139, 239)
    val () = bufn_set(b, 140, 14)
in
    ()
end

fun cff_build_fixture(): Buf = let
    val raw = bufn_make(400)
    val () = cff_bytes(raw)
    val b = buf_index_close(raw)
    val () = test_fill(b)
    val () = fixture_put32(b, 0, 1330926671) (* OTTO *)
    val () = fixture_put16(b, 4, 6)
    val () = fixture_put16(b, 6, 64)
    val () = fixture_put16(b, 8, 2)
    val () = fixture_put16(b, 10, 32)
    val () = fixture_put32(b, 12, 1128678944) (* CFF  *)
    val () = fixture_put32(b, 20, 108)
    val () = fixture_put32(b, 24, 52)
    val () = fixture_put32(b, 28, 1668112752) (* cmap *)
    val () = fixture_put32(b, 36, 160)
    val () = fixture_put32(b, 40, 48)
    val () = fixture_put32(b, 44, 1751474532) (* head *)
    val () = fixture_put32(b, 52, 208)
    val () = fixture_put32(b, 56, 54)
    val () = fixture_put32(b, 60, 1751672161) (* hhea *)
    val () = fixture_put32(b, 68, 264)
    val () = fixture_put32(b, 72, 36)
    val () = fixture_put32(b, 76, 1752003704) (* hmtx *)
    val () = fixture_put32(b, 84, 300)
    val () = fixture_put32(b, 88, 8)
    val () = fixture_put32(b, 92, 1835104368) (* maxp *)
    val () = fixture_put32(b, 100, 308)
    val () = fixture_put32(b, 104, 6)
    (* Minimal CFF v1 at 108 (len 52): Name(4), TopDICT(10), Str(2), Gsubr(2), CS(34) *)
    (* Name INDEX at 112: count=1 offSize=1 off=[1,2] 'A' -> 6 bytes (112..118) *)
    val () = fixture_put16(b, 112, 1)
    (* Top DICT INDEX at 118: count=1 offSize=1 off=[1,4] data=28 00 28 17? wait: int 34 = 173, op 17 -> 2 bytes: [173, 17], off=[1,3], total 7 bytes (118..125)? Align cleanly: off=[1,3] -> bytes at 123,124; next=125 *)
    val () = fixture_put16(b, 118, 1)
    (* 160-139=21 -> CS offset=21 relative to 108 => abs 129! *)
    (* String INDEX at 125: count=0 (2 bytes: 125..127) *)
    val () = fixture_put16(b, 125, 0)
    (* Global Subr INDEX at 127: count=0 (2 bytes: 127..129) *)
    val () = fixture_put16(b, 127, 0)
    (* CharStrings INDEX at 129: count=2 offSize=1 off=[1,2,10] data: gid0=[14], gid1=[139,139,21, 149, 6, 14] (len 6? let's do 8 bytes: 239=100,139=0,21=rmoveto, 239=hlineto, 14=endchar -> [239,139,21,239,14]=5 bytes -> off=[1,2,7], total 2+1+3+6=12 bytes, fits easily in 52B!) *)
    val () = fixture_put16(b, 129, 2)
    (* gid0: endchar *)
    (* cmap format 4 at 160: encoding record 1 (3,1,12), subtable at 172 len 32 *)
    val () = fixture_put16(b, 162, 1);
    val () = fixture_put16(b, 164, 3);
    val () = fixture_put16(b, 166, 1)
    val () = fixture_put32(b, 168, 12)
    val () = fixture_put16(b, 172, 4);
    val () = fixture_put16(b, 174, 32);
    val () = fixture_put16(b, 178, 4)
    val () = fixture_put16(b, 186, 65);
    val () = fixture_put16(b, 188, 65535)
    val () = fixture_put16(b, 192, 65);
    val () = fixture_put16(b, 194, 65535)
    val () = fixture_put16(b, 196, 65472);
    val () = fixture_put16(b, 198, 1) (* 65 - 64 = 1 *)
    (* head at 208 *)
    val () = fixture_put32(b, 220, 1594834165)
    val () = fixture_put16(b, 226, 1000)
    (* hhea at 264 *)
    val () = fixture_put16(b, 268, 800);
    val () = fixture_put16(b, 270, 65336)
    val () = fixture_put16(b, 298, 2)
    (* hmtx at 300: 2 entries *)
    val () = fixture_put16(b, 300, 500);
    val () = fixture_put16(b, 304, 600)
    (* maxp v0.5 at 308: 0x00005000, ng=2 *)
    val () = fixture_put32(b, 308, 20480);
    val () = fixture_put16(b, 312, 2)
in
    b
end

fun check_cff_ok(b: &Buf): Nat =
    case+ sfnt_parse(b) of
    | ~InvalidSfnt(error) => 1
    | ~ValidSfnt(info, loca) => let
            val () = sfnt_loca_free(loca)
            val is_cff = (
                case+ info.outline of
                | OutlineCff() => true
                | OutlineTrueType() => false
            ): bool
            val ctx = sfnt_cff_context(b, info)
            val window = sfnt_cff_glyph_window(b, ctx, 1)
            val cs_ok = window.present andalso ieq(window.length, 5)
            val gid = sfnt_map(b, info, 65)
            val m = sfnt_metrics(b, info, 1)
        in
            if is_cff
                andalso ctx.valid
                andalso cs_ok
                andalso ieq(gid, 1)
                andalso ieq(m.advance, 600)
            then
                0
            else
                1
        end

fun clear_charstring_op{n:nat}(b: !BufN(n)): void =
    if bufn_capacity(b) >= 125 then
        bufn_set(b, 124, 0)
    else
        ()

fun cff_cases(): Nat = let
    var b: Buf = cff_build_fixture()
    val ok = check_cff_ok(b)
    val () = fixture_put32(b, 308, 65536) (* invalid maxp v1.0 for OTTO *)
    val bad_maxp = rejects(b)
    val () = fixture_put32(b, 308, 20480)
    val () = buf_index_var(b)
    val () = clear_charstring_op(b)
    val () = buf_unindex_var(b) (* missing CharStrings op -> replaced by nop 0 *)
    val bad_cff = rejects(b)
    val () = buf_free(b)
in
    ok + (bad_maxp + bad_cff)
end

(* Entry checks: a corrupt count, offset or length is refused by the validation of the
   directory (or the CFF INDEX) before any table is read; the error kind names the stage. *)
fun reject_code(b: &Buf): int =
    case+ sfnt_parse(b) of
    | ~ValidSfnt(info, loca) => let
            val () = sfnt_loca_free(loca)
        in
            0
        end
    | ~InvalidSfnt(error) => (
            case+ error.kind of
            | SfntReadError() => 1
            | SfntDirectoryError() => 2
            | SfntContainerError() => 3
            | SfntOutlineError() => 4
            | SfntMetricsError() => 5
            | SfntCharacterMapError() => 6
            | SfntLocationsError() => 7
        )

fun expect_code(b: &Buf, want: int): Nat = let
    val got = reject_code(b)
in
    if ieq(got, want) then
        0
    else let
        val () = println!("event=sfnt_conformance entry_case want=", want, " got=", got)
    in
        1
    end
end

fun directory_word(at: int, value: int): Nat = let
    var b = fixture_font(Fixture4())
    val () = fixture_put16(b, at, value)
    val r = expect_code(b, 2)
    val () = buf_free(b)
in
    r
end

fun directory_dword(at: int, value: int): Nat = let
    var b = fixture_font(Fixture4())
    val () = fixture_put32(b, at, value)
    val r = expect_code(b, 2)
    val () = buf_free(b)
in
    r
end

fun entry_ttc(at: int, value: int): Nat = let
    val base = fixture_font(Fixture4())
    var ttc = wrap_in_ttc(base)
    val () = fixture_put32(ttc, at, value)
    val r = expect_code(ttc, 2)
    val () = buf_free(base)
    val () = buf_free(ttc)
in
    r
end

fun entry_cff(at: int, value: int, want: int): Nat = let
    var b: Buf = cff_build_fixture()
    val () = fixture_put32(b, at, value)
    val r = expect_code(b, want)
    val () = buf_free(b)
in
    r
end

fun entry_cff_count(value: int): Nat = let
    var b: Buf = cff_build_fixture()
    val () = fixture_put16(b, 112, value)
    val r = expect_code(b, 7)
    val () = buf_free(b)
in
    r
end

fun entry_cases(): Nat =
    directory_word(4, 65535)
        + directory_word(4, 0)
        + directory_word(4, 4096)
        + directory_dword(20, 2147483644)
        + directory_dword(20, SIGNED_INT_MAX_VALUE)
        + directory_dword(24, SIGNED_INT_MAX_VALUE)
        + entry_ttc(8, SIGNED_INT_MAX_VALUE)
        + entry_ttc(8, 4097)
        + entry_ttc(12, 2147483640)
        + entry_ttc(12, 4)
        + entry_cff(20, 2147483640, 2)
        + entry_cff(24, SIGNED_INT_MAX_VALUE, 2)
        + entry_cff(24, 2, 4)
        + entry_cff_count(65535)
        + entry_cff_count(4000)

fun run(): Nat = let
    val good = valid_maps()
    val malformed = invalid_cases()
    val short = truncation_cases()
    val range = range_mapping()
    val ttc = ttc_cases()
    val cff = cff_cases()
    val entry = entry_cases()
    val () = println!(
        "event=sfnt_conformance mapping_errors=",
        good,
        " malformed_errors=",
        malformed,
        " truncation_errors=",
        short,
        " range_errors=",
        range,
        " ttc_errors=",
        ttc,
        " cff_errors=",
        cff,
        " entry_errors=",
        entry
    )
in
    good
        + malformed
        + short
        + range
        + ttc
        + cff
        + entry
        + missing_source()
        + bad_glyph_ids()
        + bind_cases()
end

implement main0() = if igt(run(), 0) then exit(1) else ()
