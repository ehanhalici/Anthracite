staload "mem.sats"
staload "data_text/script/script_types.sats"
staload "data_text/bidi/bidi_types.sats"

(* Logical shaping partitions. These scalar ranges borrow the analysis view;
   they are not visual glyph order, font selections or pixel line boxes. The scalar range is
   natural and never reversed (start <= finish): every item is built from a checked range. *)
typedef NativeTextItem = [s,f:nat | s <= f] @{
    start = int(s),
    finish = int(f),
    sourceStart = int,
    sourceEnd = int,
    level = BidiLevel,
    script = ScriptCode
}

(* n items in n rows, allocated once: a row below n is a proven index. *)
datavtype NativeTextItemsOf(n:int) =
    {n:nat} NativeTextItems(n) of (arrayptr(NativeTextItem, n), int(n))

vtypedef NativeTextItems = [n:nat] NativeTextItemsOf(n)

datatype NativeItemsFailure =
      ItemsCapacity
    | ItemsAdvance

datavtype NativeItemsRead =
      NativeItemsAccepted of NativeTextItems
    | NativeItemsRejected of NativeItemsFailure
