(* Emoji clusters on the monochrome emoji face (the vendored Noto Emoji): a skin tone modifier
   (U+1F3FB..U+1F3FF) after its base and a ZWJ family sequence are folded by the face's ccmp
   ligatures into one glyph, as wide as the bare base. Without its layout tables the modifier
   would stay a second glyph (a full-width colour swatch drawn as a box). The lookup that
   deletes glyphs (a Multiple lookup with empty sequences) is kept inert, so the rest of the
   face's GSUB still loads (ot_multiple_lookup_parse_bound).
   Arguments: generated asset directory, Unicode source directory, primary face, emoji face. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "os/process.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/text/span/font_span.sats"
staload "data_font/native/ownership/font_native_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
#include "support/test_font_files.hats"
#include "support/test_errors.hats"

#define FONT_PIXELS 16
(* A run that is not shaped reports no glyph count. *)
#define NO_GLYPHS ~1

typedef Cluster = @{
    width = int,
    glyphs = int
}

fun bytes(s: string): Buf = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val n = (
        case+ strlen_of(s) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    val bn = bufn_make(max(n, 1))

    fun copy{c,k,j:nat} .<k>. (left: int(k), s: string, b: !BufN(c), i: int(j)): void =
        if left = 0 then
            ()
        else if i < bufn_capacity(b) then let
            val () = bufn_set(b, i, cstr_byte(s, i))
        in
            copy(left - 1, s, b, i + 1)
        end else
            ()
in
    let
        val () = copy(n, s, bn, 0)
        var b = buf_index_close(bn)
        val () = buf_extend(b, n)
    in
        b
    end
end

fun run_glyphs(run: !FontNativeRun): int = let
    val+ FontNativeRun(positioned, token) = run
in
    (glyph_position_meta(positioned)).live
end

(* The glyph count of the first run slot: the whole cluster is one item on the emoji face. *)
fun first_slot_glyphs{l:addr}{n:nat}(pf: !array_v(FontSpanSlot, l, n) | p: ptr(l), n: int(n)): int =
    if n = 0 then
        NO_GLYPHS
    else let
        prval (head, tail) = array_v_uncons(pf)
        val glyphs = (
            case+ !p of
            | @Some_vt(run) => let
                    val count = run_glyphs(run)
                    prval () = fold@(!p)
                in
                    count
                end
            | None_vt() => NO_GLYPHS
        ): int
        prval () = pf := array_v_cons(head, tail)
    in
        glyphs
    end

fun layout_glyphs{n:nat}(layout: !FontSpanLayoutOf(n)): int = let
    val+ @FontSpanLayout(analysis, items, runs, parts, order, count, width, direction) = layout
    val+ @FontSpanRuns(pf, pfgc | p, slots) = runs
    val glyphs = first_slot_glyphs(pf | p, slots)
    prval () = fold@(runs)
    prval () = fold@(layout)
in
    glyphs
end

fun cluster(f: !Font, s: string): Cluster = let
    val b = bytes(s)
    val result = (
        case+ font_text_row_plan(f, b, buf_len(b)) of
        | ~FontSpanAccepted(layout) => let
                val c = @{width = font_span_width(layout), glyphs = layout_glyphs(layout)}
                val () = font_span_dispose(layout)
            in
                c
            end
        | ~FontSpanRejected(e) => @{width = 0, glyphs = NO_GLYPHS}
    ): Cluster
    val () = buf_free(b)
in
    result
end

(* The modified (or joined) cluster is one glyph as wide as the bare base, which is one glyph
   with ink width. *)
fun folded(f: !Font, label: string, base: string, joined: string): Nat = let
    val a = cluster(f, base)
    val c = cluster(f, joined)
    val ok =
        igt(a.width, 0)
            andalso ieq(a.glyphs, 1)
            andalso ieq(c.glyphs, 1)
            andalso ieq(c.width, a.width)
    val () = println!(
        "event=emoji_cluster case=",
        label,
        " base_width=",
        a.width,
        " base_glyphs=",
        a.glyphs,
        " width=",
        c.width,
        " glyphs=",
        c.glyphs,
        " ok=",
        ok
    )
in
    test_miss(ok)
end

fun clusters(f: !Font): Nat =
    folded(f, "thumbs_tone1", "👍", "👍🏻")
        + folded(f, "thumbs_tone2", "👍", "👍🏼")
        + folded(f, "thumbs_tone3", "👍", "👍🏽")
        + folded(f, "thumbs_tone4", "👍", "👍🏾")
        + folded(f, "thumbs_tone5", "👍", "👍🏿")
        + folded(f, "wave_tone3", "👋", "👋🏽")
        + folded(f, "family_zwj", "👨", "👨‍👩‍👧")

fun enabled(f: !Font): Nat = let
    val location: NativeAssetLocation = @{generated = argument_at(1), source = argument_at(2)}
in
    case+ font_text_enable(f, location) of
    | ~FontTextEnabled() => clusters(f)
    | ~FontTextAlreadyEnabled() => clusters(f)
    | ~FontTextAssetsFailed(e) => let
            val () = println!("event=emoji_cluster status=failed reason=assets")
        in
            1
        end
end

implement main0() = let
    val f = font_open()
    val primary = font_use_file(f, argument_at(3))
    val emoji = font_use_emoji_file(f, argument_at(4))
    val () = font_set_px(f, FONT_PIXELS)
    val errors: Nat =
        if primary andalso emoji then
            enabled(f)
        else let
            val () = println!("event=emoji_cluster status=failed reason=fonts")
        in
            1
        end
    val () = font_free(f)
    val count: int = errors
    val () = print_string("event=emoji_cluster_contracts errors=")
    val () = print_int(count)
    val () = print_newline()
in
    if igt(count, 0) then exit(1) else ()
end
