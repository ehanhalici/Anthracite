#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "flag.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "data_ast/layout/layout.sats"
staload "data_ast/document/doc.sats"
#include "mem_array.hats"

macdef LAYOUT_ROOM_INITIAL = 16
macdef LAYOUT_RECORD_BYTES = 16
(* The wrap columns before the first layout: the default text column (100 characters). *)
macdef LAYOUT_DEFAULT_WRAP_COLUMNS = 100

fn record_unset():<> LayoutRecord = @{y = 0LL, extent = 0LL}

fn head_unset():<> LayoutHead =
    @{
        version = ~1,
        key = 0,
        read = Off,
        height = 0LL,
        wrap = LAYOUT_DEFAULT_WRAP_COLUMNS,
        raw = @{first = ~1, last = ~2, edited = ~1},
        dirty = @(~1, ~2),
        refused = Off
    }

implement layout_open() =
    LAYOUT(
        head_unset(),
        mem_array_make_elt<LayoutRecord>(i2sz(LAYOUT_ROOM_INITIAL), record_unset()),
        LAYOUT_ROOM_INITIAL
    )

implement layout_dispose(layout) = let
    val+ ~LAYOUT(_, records, room) = layout
in
    mem_array_free<LayoutRecord>(records, i2sz(room))
end

implement layout_bytes(layout) = let
    val+ LAYOUT(_, _, room) = layout
in
    LAYOUT_RECORD_BYTES * room
end

(* A line or node added since the last layout has no record yet: it reads as an unset one, 0, until
   the next layout stores it. *)
fn record_at(layout: !Layout, record: Nat):<!ntm> LayoutRecord = let
    val+ LAYOUT(_, records, room) = layout
in
    if record < room then
        arrayptr_get_at_gint<LayoutRecord>(records, record)
    else
        record_unset()
end

implement layout_record_top(layout, record) = let
    val r = record_at(layout, record)
in
    r.y
end

implement layout_record_extent(layout, record) = let
    val r = record_at(layout, record)
in
    r.extent
end

(* Record r written: a table without room for it at least doubles, up to every record there may be;
   the records in between are unset. *)
fn record_store{r:nat | r < LAYOUT_RECORDS_MAX}(
    layout: &Layout >> _,
    r: int(r),
    record: LayoutRecord
):<1> void = let
    val+ @LAYOUT(_, records, room) = layout
    val held = room
in
    if r < held then let
        val () = arrayptr_set_at_gint<LayoutRecord>(records, r, record)
        prval () = fold@(layout)
    in
    end else let
        val wider = max(r + 1, min(2 * held, LAYOUT_RECORDS_LIMIT))
        val () =
            records :=
                mem_array_grow<LayoutRecord>(records, i2sz(held), i2sz(wider), record_unset())
        val () = room := wider
        val () = arrayptr_set_at_gint<LayoutRecord>(records, r, record)
        prval () = fold@(layout)
    in
    end
end

implement layout_line_store(layout, line, y, step) =
    record_store(layout, line, @{y = y, extent = step})

implement layout_record_store_top(layout, record, y) = let
    val held = record_at(layout, record)
in
    record_store(layout, record, @{y = y, extent = held.extent})
end

implement layout_record_store_extent(layout, record, height) = let
    val held = record_at(layout, record)
in
    record_store(layout, record, @{y = held.y, extent = height})
end

implement layout_cache_extent(layout) = let
    val+ LAYOUT(head, _, _) = layout
in
    head.height
end

fn same_view(a: Toggle, b: Toggle):<> bool =
    case+ a of
    | On() => (
            case+ b of
            | On() => true
            | Off() => false
        )
    | Off() =>
        case+ b of
        | On() => false
        | Off() => true

implement layout_cache_matches(layout, version, key, read) = let
    val+ LAYOUT(head, _, _) = layout
in
    head.version = version andalso head.key = key andalso same_view(head.read, read)
end

implement layout_cache_keep(layout, version, key, height, read, wrap) = let
    val+ @LAYOUT(head, _, _) = layout
    val () = head.version := version
    val () = head.key := key
    val () = head.height := height
    val () = head.read := read
    val () = head.wrap := wrap
    val () = head.dirty := @(~1, ~2)
    val () = head.refused := Off
    prval () = fold@(layout)
in
end

implement layout_cache_drop(layout) = let
    val+ @LAYOUT(head, _, _) = layout
    val () = head.version := ~1
    val () = head.dirty := @(~1, ~2)
    prval () = fold@(layout)
in
end

implement layout_refuse(layout) = let
    val+ @LAYOUT(head, _, _) = layout
    val before = head.refused
    val () = head.refused := On
    prval () = fold@(layout)
in
    case+ before of
    | On() => false
    | Off() => true
end

implement layout_wrap(layout) = let
    val+ LAYOUT(head, _, _) = layout
in
    head.wrap
end

implement layout_raw_matches(layout, raw) = let
    val+ LAYOUT(head, _, _) = layout
in
    head.raw.first = raw.first andalso head.raw.last = raw.last andalso head.raw.edited = raw.edited
end

implement layout_edited_line(layout) = let
    val+ LAYOUT(head, _, _) = layout
in
    head.raw.edited
end

implement layout_raw_store(layout, raw) = let
    val+ @LAYOUT(head, _, _) = layout
    val () = head.raw := raw
    prval () = fold@(layout)
in
end

implement layout_dirty_lines(layout) = let
    val+ LAYOUT(head, _, _) = layout
in
    head.dirty
end

implement layout_mark_dirty(layout, first, last) = let
    val+ @LAYOUT(head, _, _) = layout
    val @(old_first, old_last) = head.dirty
    val dirty = (
        if old_first < 0 then
            @(first, last)
        else
            @(min(old_first, first), max(old_last, last))
    ): DirtyLines
    val () = head.dirty := dirty
    prval () = fold@(layout)
in
end
