#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequences.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"

fun view_unbound(): GsubSequenceView = let
    val () = println!("event=sequence_query status=rejected reason=sequence_outside_image")
in
    @{matched = false, span = @{offset = 0, length = 0}, count = 0}
end

fun view_at{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpan,
    s: OtSpanAt(o, l)
): GsubSequenceView =
    if s.length < 2 then
        view_unbound()
    else let
        val count = ot_u16n(b, s, 0)
    in
        @{matched = true, span = span, count = count}
    end

(* The slot of the glyph is a set: the coverage total is the set count. *)
implement gsub_sequences_query_info_in{n,m}(b, info, glyph) = let
    val slot = ot_coverage_slot_bound{n,m}(b, info.coverage, glyph)
in
    if not(slot.found) then
        @{matched = false, span = @{offset = 0, length = 0}, count = 0}
    else let
        val child = gsub_sequence_child_in(b, info, slot.at)
        val s = ot_span_lift(child.span)
    in
        if ot_span_in(bufn_len(b), s) then
            view_at(b, child.span, s)
        else
            view_unbound()
    end
end

fun image_log(): GsubSequenceView = let
    val () = println!("event=sequence_query status=rejected reason=image_shorter_than_table")
in
    @{matched = false, span = @{offset = 0, length = 0}, count = 0}
end

(* The subtable was bound to the first m bytes of its image: read with fewer, it is a logged miss. *)
fun viewed{n,m:nat}(b: !BufN(n), info: GsubSequenceInfoOf(m), glyph: int): GsubSequenceView =
    if info.image <= bufn_capacity(b) then
        gsub_sequences_query_info_in{n,m}(b, info, glyph)
    else
        image_log()

implement gsub_sequences_query(b, table, glyph) = let
    val+ GsubSequences(info) = table
    val () = buf_index_borrow(b)
    val r = viewed(b, info, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

fun glyph_unbound(): [r:nat | r <= 65535] int(r) = let
    val () = println!("event=sequence_glyph status=rejected reason=glyph_outside_image")
in
    0
end

(* The glyph lies inside the sequence (2 + 2*(index+1) <= length) once the view is bound. *)
implement gsub_sequence_glyph_n(b, view, index) = let
    val s = ot_span_lift(view.span)
in
    if not(ot_span_in(bufn_len(b), s)) then
        glyph_unbound()
    else if 2 + 2 * (index + 1) > s.length then
        glyph_unbound()
    else
        ot_u16n(b, s, 2 + 2 * index)
end

implement gsub_sequence_glyph(b, view, index) = let
    val () = buf_index_borrow(b)
    val r = gsub_sequence_glyph_n(b, view, index)
    val () = buf_unindex_borrow(b)
in
    r
end

(* The 1-based choice is below or at the count of the opened view; its glyph is choice-1. *)
fun picked{nb:nat}{n,c:int}(
    b: !BufN(nb),
    view: GsubSequenceViewOf(n),
    glyph: int,
    choice: int(c)
): GsubSingleResult =
    if not(view.matched) then
        @{matched = false, glyph = glyph}
    else if choice < 1 then
        @{matched = false, glyph = glyph}
    else if choice > view.count then
        @{matched = false, glyph = glyph}
    else
        @{matched = true, glyph = gsub_sequence_glyph_n(b, view, choice - 1)}

(* The one lift of the plain choice (a feature value of the run engine) of the faces below. *)
implement gsub_alternate_select_info_in{n,m}(b, info, glyph, choice) =
    picked(b, gsub_sequences_query_info_in{n,m}(b, info, glyph), glyph, airlock_int(choice))

fun selected{n,m:nat}(
    b: !BufN(n),
    info: GsubSequenceInfoOf(m),
    glyph: int,
    choice: int
): GsubSingleResult =
    if info.image <= bufn_capacity(b) then
        gsub_alternate_select_info_in{n,m}(b, info, glyph, choice)
    else let
        val v = image_log()
    in
        @{matched = false, glyph = glyph}
    end

implement gsub_alternate_select(b, table, glyph, choice) = let
    val+ GsubSequences(info) = table
    val () = buf_index_borrow(b)
    val r = selected(b, info, glyph, choice)
    val () = buf_unindex_borrow(b)
in
    r
end

implement gsub_sequences_dispose(table) = let
    val+ ~GsubSequences(info) = table
in
    ()
end
