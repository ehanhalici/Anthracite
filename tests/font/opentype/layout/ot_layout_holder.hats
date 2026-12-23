staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_parse.sats"
staload "data_font/opentype/layout/ot_layout_header.sats"
staload "data_font/opentype/layout/ot_layout_records.sats"
staload "data_font/opentype/layout/ot_layout_language.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"
staload "data_font/opentype/layout/ot_layout_plan.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/opentype/shape/ot_shape_schedule.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph_types.sats"
staload "data_font/opentype/substitution_graph/ot_substitution_graph.sats"
staload "data_font/opentype/position_lookup/ot_position_graph_types.sats"
staload "data_font/opentype/position_lookup/ot_position_graph.sats"
staload "font/opentype/layout/ot_layout_holder.sats"
#include "font/opentype/tables/opentype_doors.hats"

(* A table parsed over the indexed image: the span is bound to it once, the table is bound to the image it
   is parsed from (its capacity). *)
fun ot_layout_parse_held{kind:int}{nb:nat}(
    b: !BufN(nb),
    span0: OtSpan,
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities
): OtLayoutRead(kind) = let
    val s = ot_span_lift(span0)
in
    if ot_span_in(bufn_len(b), s) then (
        case+ ot_layout_parse_n(b, s, domain, caps) of
        | ~LayoutBoundRejected(e) => LayoutRejected(e)
        | ~LayoutBoundAccepted(t) => LayoutAccepted(OtLayoutStructure(bufn_capacity(b), t))
    ) else
        LayoutRejected(ot_error(OtBounds(), span0))
end

fun ot_layout_parse{kind:int}(
    b: !Buf,
    span: OtSpan,
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities
): OtLayoutRead(kind) = let
    val () = buf_index_borrow(b)
    val r = ot_layout_parse_held(b, span, domain, caps)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_layout_info{kind:int}(table: !OtLayoutTable(kind, 0)): OtLayoutInfo = let
    val+ OtLayoutStructure(m, inner) = table
    val info = ot_layout_table_info(inner)
in
    @{
        span = info.span,
        scripts = info.scripts,
        features = info.features,
        lookups = info.lookups,
        lookupCount = info.lookupCount,
        variations = info.variations
    }
end

fun ot_layout_dispose{kind:int}(table: OtLayoutTable(kind, 0)): void = let
    val+ ~OtLayoutStructure(m, inner) = table
in
    ot_layout_dispose_of(inner)
end

(* The table was parsed over the first m bytes of its image: the one comparison of a query. *)
fun ot_layout_table_fits{nb,m:nat}(b: !BufN(nb), m: int(m)): bool(m <= nb) = m <= bufn_capacity(b)

fun ot_layout_plain_child{m:nat}(c: OtChildOf(m)): OtChild = @{kind = c.kind, span = c.span}

(* A child of a stored descriptor bound to the first m bytes of the image: a span outside them is None. *)
fun ot_layout_child_bound{m:nat}(m: int(m), c: OtChild): Option_vt(OtChildOf(m)) = let
    val s = ot_span_lift(c.span)
in
    if ot_span_in(m, s) then
        Some_vt(@{kind = c.kind, span = s})
    else
        None_vt()
end

fun ot_layout_invalid_child(): OtChild = @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}

(* A search in a list whose rows do not fit its span (never a validated one) is logged and finds
   nothing. *)
fun ot_record_find_missed(): void =
    println!("event=ot_record_find status=rejected reason=list_outside_image")

(* The stored script list is bound to the image once; a descriptor outside it finds nothing. A list
   whose rows do not fit finds neither the tag nor the default script, each search logged. *)
fun ot_script_select{nb:nat}(b: !BufN(nb), info: &OtLayoutInfo, tag: OtTag): OtChild =
    case+ ot_layout_info_bind(b, info) of
    | ~None_vt() => @{kind = ChildMissing(), span = @{offset = 0, length = 0}}
    | ~Some_vt(bound) => let
            val scripts = bound.scripts
        in
            if ot_records_fit(scripts) then
                ot_layout_plain_child{nb}(ot_script_select_of{nb,nb}(b, scripts, tag))
            else let
                val () = ot_record_find_missed()
                val () = ot_record_find_missed()
            in
                @{kind = ChildMissing(), span = @{offset = 0, length = 0}}
            end
        end

fun ot_language_default{nb:nat}(b: !BufN(nb), script: OtChild): OtChild =
    case+ script.kind of
    | ChildMissing() => script
    | ChildInvalid() => script
    | ChildPresent() => (
            case+ ot_layout_child_bound(bufn_len(b), script) of
            | ~None_vt() => ot_layout_invalid_child()
            | ~Some_vt(bound) => let
                    val c = ot_language_default_of{nb,nb}(b, bound)
                in
                    ot_layout_plain_child{nb}(c)
                end
        )

(* The language list of a script table (header 4) inside the image: a script shorter than the list
   head is a list of no rows, logged. Only the tests name a language; the program shapes with the
   default one. *)
fun ot_language_list_held{nb:nat}{o,l:nat | o + l <= nb}(
    b: !BufN(nb),
    s: OtSpanAt(o, l)
): OtRecordListOf(nb) = let
    val cap = bufn_capacity(b)
in
    if s.length < 4 then let
        val () = println!("event=ot_records status=rejected reason=list_outside_image")
    in
        @{span = s, header = 4, count = 0}
    end else let
        val count = ot_u16_at(b, s, 2)
    in
        @{span = s, header = 4, count = count}
    end
end

(* The language of the tag in a present script, else the script's default one. *)
fun ot_language_named_of{nb:nat}(
    b: !BufN(nb),
    script: OtChildOf(nb),
    tag: OtTag
): OtChildOf(nb) = let
    val r = ot_language_list_held(b, script.span)
in
    if ot_records_fit(r) then let
        val found = ot_record_find_n(b, r, tag)
    in
        if found.found then
            ot_record_child_n(b, r, found.index)
        else
            ot_language_default_of{nb,nb}(b, script)
    end else let
        val () = ot_record_find_missed()
    in
        ot_language_default_of{nb,nb}(b, script)
    end
end

fun ot_language_named_held{nb:nat}(b: !BufN(nb), script: OtChild, tag: OtTag): OtChild =
    case+ script.kind of
    | ChildMissing() => script
    | ChildInvalid() => script
    | ChildPresent() => (
            case+ ot_layout_child_bound(bufn_len(b), script) of
            | ~None_vt() => ot_layout_invalid_child()
            | ~Some_vt(bound) => let
                    val c = ot_language_named_of{nb}(b, bound, tag)
                in
                    ot_layout_plain_child{nb}(c)
                end
        )

fun ot_language_named(b: !Buf, script: OtChild, tag: OtTag): OtChild = let
    val () = buf_index_borrow(b)
    val r = ot_language_named_held(b, script, tag)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_layout_refused(): OtError = ot_error(OtBounds(), @{offset = 0, length = 0})

(* A language system outside the image is a rejection, as one outside the table. *)
fun ot_stage_plan_held{kind:int}{nb,m,f:nat | m <= nb}(
    b: !BufN(nb),
    inner: !OtLayoutTableAt(kind, m, f),
    m: int(m),
    language: OtChild,
    set: !OtFeatureSet
): OtPlanReadAt(kind, f) =
    case+ language.kind of
    | ChildMissing() => ot_stage_plan_of{kind}{nb,m,f}(
            b,
            inner,
            @{kind = LanguageMissing(), span = @{offset = 0, length = 0}},
            set
        )
    | ChildInvalid() => PlanRejected(ot_error(OtBounds(), language.span))
    | ChildPresent() => (
            case+ ot_layout_child_bound(m, language) of
            | ~None_vt() => PlanRejected(ot_error(OtBounds(), language.span))
            | ~Some_vt(bound) =>
                ot_stage_plan_of{kind}{nb,m,f}(b, inner, ot_language_of{m}(bound), set)
        )

fun ot_stage_plan{kind:int}{nb:nat}(
    b: !BufN(nb),
    table: !OtLayoutTable(kind, 0),
    language: OtChild,
    set: !OtFeatureSet
): OtPlanRead(kind) = let
    val+ OtLayoutStructure(m, inner) = table
in
    if ot_layout_table_fits(b, m) then
        ot_stage_plan_held(b, inner, m, language, set)
    else
        PlanRejected{kind,0}(ot_layout_refused())
end

fun ot_stage_plan_requested_held{kind:int}{nb,m,f:nat | m <= nb}(
    b: !BufN(nb),
    inner: !OtLayoutTableAt(kind, m, f),
    m: int(m),
    language: OtChild,
    set: !OtFeatureSet
): OtPlanReadAt(kind, f) =
    case+ language.kind of
    | ChildMissing() => ot_stage_plan_requested_of{kind}{nb,m,f}(
            b,
            inner,
            @{kind = LanguageMissing(), span = @{offset = 0, length = 0}},
            set
        )
    | ChildInvalid() => PlanRejected(ot_error(OtBounds(), language.span))
    | ChildPresent() => (
            case+ ot_layout_child_bound(m, language) of
            | ~None_vt() => PlanRejected(ot_error(OtBounds(), language.span))
            | ~Some_vt(bound) =>
                ot_stage_plan_requested_of{kind}{nb,m,f}(b, inner, ot_language_of{m}(bound), set)
        )

fun ot_stage_plan_requested{kind:int}{nb:nat}(
    b: !BufN(nb),
    table: !OtLayoutTable(kind, 0),
    language: OtChild,
    set: !OtFeatureSet
): OtPlanRead(kind) = let
    val+ OtLayoutStructure(m, inner) = table
in
    if ot_layout_table_fits(b, m) then
        ot_stage_plan_requested_held(b, inner, m, language, set)
    else
        PlanRejected{kind,0}(ot_layout_refused())
end

(* A lookup index outside 0 .. count - 1, or of a list that does not hold its count of offset words, is
   invalid. *)
fun ot_lookup_span{nb:nat}(b: !BufN(nb), info: OtLayoutInfo, index: int): OtChild = let
    var li: OtLayoutInfo = info
in
    case+ ot_layout_info_bind(b, li) of
    | ~None_vt() => ot_layout_invalid_child()
    | ~Some_vt(bound) => let
            val i = airlock_int(index)
            val ls = bound.lookups
            val lc = bound.lookupCount
        in
            if 2 + 2 * lc > ls.length then
                ot_layout_invalid_child()
            else if i < 0 then
                ot_layout_invalid_child()
            else if i >= lc then
                ot_layout_invalid_child()
            else let
                val c = ot_lookup_span_of{nb,nb}(b, ls, lc, i)
            in
                ot_layout_plain_child{nb}(c)
            end
        end
end

fun ot_shape_schedule_parse{kind:int}{nb:nat}(
    b: !BufN(nb),
    t: !OtLayoutTable(kind, 0),
    domain: OtLayoutDomain(kind),
    request: OtShapeRequest,
    masks: OtShapeMasks,
    font: int,
    glyphs: int
): OtShapeRead(kind) = let
    val+ OtLayoutStructure(m, inner) = t
    val info = ot_layout_table_info(inner)
    and i = ot_face_id_of(font)
    and g = ot_glyph_domain_of(glyphs)
in
    if not(ot_layout_table_fits(b, m)) then
        ShapeRejected(ot_layout_refused())
    else if i < 1 then
        ShapeRejected(ot_error(OtReference(), info.span))
    else if g < 1 then
        ShapeRejected(ot_error(OtReference(), info.span))
    else
        ot_shape_schedule_parse_of(b, inner, domain, request, masks, i, g)
end

(* The graph of the box holds the length of the image it is parsed from. *)
fun ot_substitution_graph_parse{nb:nat}(
    b: !BufN(nb),
    table: !OtLayoutTable(1, 0),
    font: int,
    glyphs: int
): OtSubstitutionGraphRead = let
    val+ OtLayoutStructure(m, inner) = table
    val info = ot_layout_table_info(inner)
    and i = ot_face_id_of(font)
    and g = ot_glyph_domain_of(glyphs)
in
    if not(ot_layout_table_fits(b, m)) then
        SubstitutionGraphRejected(ot_layout_refused())
    else if i < 1 then
        SubstitutionGraphRejected(ot_error(OtGlyphDomain(), info.span))
    else if g < 1 then
        SubstitutionGraphRejected(ot_error(OtGlyphDomain(), info.span))
    else
        case+ ot_substitution_graph_parse_bound(b, inner, i, g) of
        | ~SubstitutionGraphBoundRejected(e) => SubstitutionGraphRejected(e)
        | ~SubstitutionGraphBoundAccepted(graph) =>
            SubstitutionGraphAccepted(OtSubstitutionGraph(bufn_capacity(b), graph))
end

fun ot_position_graph_parse{nb:nat}(
    b: !BufN(nb),
    table: !OtLayoutTable(2, 0),
    font: int,
    glyphs: int
): OtPositionGraphRead = let
    val+ OtLayoutStructure(m, inner) = table
    val info = ot_layout_table_info(inner)
    and i = ot_face_id_of(font)
    and g = ot_glyph_domain_of(glyphs)
in
    if not(ot_layout_table_fits(b, m)) then
        PositionGraphRejected(ot_layout_refused())
    else if i < 1 then
        PositionGraphRejected(ot_error(OtGlyphDomain(), info.span))
    else if g < 1 then
        PositionGraphRejected(ot_error(OtGlyphDomain(), info.span))
    else
        case+ ot_position_graph_parse_bound(b, inner, i, g) of
        | ~PositionGraphBoundRejected(e) => PositionGraphRejected(e)
        | ~PositionGraphBoundAccepted(graph) =>
            PositionGraphAccepted(OtPositionGraph(bufn_capacity(b), graph))
end
