#include "./../support/test_compare.hats"
#include "foundation/quotient.hats"

fun math_heights{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    lh: PxSumNat
): bool =
    if i >= n then
        true
    else let
        (* A display formula is at least one padded line and grows with its measured ink (bind_mathb_height). *)
        val matches =
            if is_kind(doc_node_kind_at(d, i), KMathb) then
                ige(test_node_height(d, i), doc_math_block_height(lh))
            else
                true
    in
        matches andalso math_heights(d, n, i + 1, lh)
    end

fun math_geometry_case{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    mode: ViewMode,
    width: Px
): bool = let
    val root = buf_make(0)
    var cache: Cache = cache_empty()
    var scratch = buf_make(0)
    val () = cache_work_begin(cache, test_now(), cache_work_quota_default())
    val () = rend_begin(r, 640, 480)
    val () = draw_doc(f, r, d, 0, 36, width, 400, 0LL, font_line_h(f), root, cache, scratch, mode)
    val lh = font_document_line_px(f, font_line_h(f))
    val version = doc_layout_version(d)
    val height = test_layout_height(d)
    val correct = math_heights(d, doc_node_count(d), 0, lh)
    val () = font_work_publish(f)
    val () = performance_enable(1)
    val () = performance_reset()
    val () = cache_work_begin(cache, test_now(), cache_work_quota_default())
    val () = rend_begin(r, 640, 480)
    val () = draw_doc(f, r, d, 0, 36, width, 400, 0LL, font_line_h(f), root, cache, scratch, mode)
    val () = font_work_publish(f)
    val stable =
        ieq(version, doc_layout_version(d))
            andalso ieq(height, test_layout_height(d))
            andalso performance_value(PERF_WRAP_BUILDS) = 0ULL
            andalso performance_value(PERF_LAYOUT_BUILDS) = 0ULL
    val () = performance_enable(0)
    val () = pending_work_publish(cache_free(cache))
    val () = buf_free(scratch)
    val () = buf_free(root)
in
    correct andalso stable
end

fun push_math_spaces{n:nat} .<n>. (b: &Buf >> _, left: int(n)): void =
    if left > 0 then let
        val () = buffer_append_string(b, "\\ ")
    in
        push_math_spaces(b, left - 1)
    end else
        ()

(* A fraction whose denominator is wider than PX_MAX (TeX spaces, each a third of a line wide): its
   box is cut at that bound, and the block is laid out and drawn as any other. *)
fun math_past_width_bound(f: !Font, r: !Rend): bool = let
    var d: Doc = doc_open()
    var text = bytes("$$\\frac{x}{")
    val space = max(1, font_line_h(f) / 3)
    val () = push_math_spaces(text, quotient(PX_MAX_VALUE, space) + 10)
    val () = buffer_append_string(text, "}$$\n")
    val length = buf_len(text)
    val () = doc_insert_buf(d, text)
    val () = buf_free(text)
    val drawn = math_geometry_case(f, r, d, ViewRead, 640)
    val () = pending_work_publish(doc_free(d))
in
    drawn
end

fun math_geometry(f: !Font, r: !Rend): Nat = let
    var d: Doc = doc_open()
    val text = bytes("$$ x^{∞}+y_1 $$\n\n$$\\sqrt{x^2}$$\n")
    val length = buf_len(text)
    val () = doc_insert_buf(d, text)
    val () = buf_free(text)
    val previous = font_get_px(f)
    val () = font_set_px(f, 18)
    val read = math_geometry_case(f, r, d, ViewRead, 640)
    val edit = math_geometry_case(f, r, d, ViewEdit, 480)
    val () = font_set_px(f, 24)
    val large = math_geometry_case(f, r, d, ViewRead, 480)
    val () = font_set_px(f, 28)
    val larger = math_geometry_case(f, r, d, ViewRead, 640)
    val () = font_set_px(f, 96)
    val wide = math_past_width_bound(f, r)
    val () = font_set_px(f, previous)
    val () = pending_work_publish(doc_free(d))
    val () = println!(
        "event=math_geometry read=",
        read,
        " edit=",
        edit,
        " large=",
        large,
        " larger=",
        larger,
        " past_width_bound=",
        wide
    )
in
    test_miss(read andalso edit andalso large andalso larger andalso wide)
end
