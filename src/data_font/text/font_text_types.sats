staload "mem.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "data_font/text/font_text_metrics.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/face_id.sats"

(* Entries behind the head are a chain indexed by its length, so release, search and trimming recurse on the structure. *)
datavtype FontTextChain(n:int) =
      FontTextEnd(0)
    | {n:nat} FontTextLink(n + 1) of (Buf, FontSpanLayout, FontPx, FontTextChain(n))

vtypedef FontTextChainAny = [n:nat] FontTextChain(n)

datavtype FontTextCache =
    {n:nat} FontTextCache of (Buf, FontSpanLayout, FontPx, FontTextChain(n))

(* Keeps the first count entries of the chain that fit the byte budget and releases the rest: the count is a natural
   and counts down to 0. *)
fun font_text_cache_retain_sized{c:nat}{k:int}(
    slot: Option_vt(FontTextCache),
    count: int(c),
    bytes: int(k)
):<1> FontTextChainAny

(* The last field is the session's reusable copy buffer for raw (pointer) text: a draw or width
   request from a C string is copied there instead of into a fresh buffer per call. *)
datavtype FontTextSession =
    FontTextSession of (
        NativeTextAssets,
        Option_vt(FontTextCache),
        FaceId,
        FaceId,
        FontTextMetrics,
        Buf
    )

(* The renderer or extra slot of a text query frame that has nothing to put there. *)
datatype FontTextNone =
    FontTextNone

datavtype FontTextEnable =
      FontTextEnabled
    | FontTextAlreadyEnabled
    | FontTextAssetsFailed of NativeAssetError

(* A text result is a flat record sealed by a linear proof: no box per query, and a caller
   still cannot drop it unread (the seal is only opened by font_text_open). The error field
   is meaningful only when issue is FontTextFailed; value is 0 unless issue is FontTextReady. *)
dataview FontTextSeal =
    FontTextSealed

datatype FontTextIssue =
      FontTextReady
    | FontTextInactive
    | FontTextFailed

(* The value is a natural at most m: a pixel width (m = SPAN_PX_MAX, a screen coordinate), a direction code
   (m = 1) or a hit offset (no static bound). *)
typedef FontTextReadOf(m:int) = [v:nat | v <= m] @{
    issue = FontTextIssue,
    value = int(v),
    error = FontSpanFailure
}

typedef FontTextRead = [v:nat] @{
    issue = FontTextIssue,
    value = int(v),
    error = FontSpanFailure
}

vtypedef FontTextResultOf(m:int) = (FontTextSeal | FontTextReadOf(m))
vtypedef FontTextResult = (FontTextSeal | FontTextRead)
(* The result of a draw or a width request: its value is a pixel width. *)
vtypedef FontTextPixels = FontTextResultOf(SPAN_PX_MAX)

fun font_text_valued{v:nat}(value: int(v)):<> FontTextResultOf(v)
fun font_text_unready():<> FontTextResultOf(0)
fun font_text_layout_error(error: FontSpanFailure):<> FontTextResultOf(0)
fun font_text_open(result: FontTextResult):<> FontTextRead
fun font_text_open_pixels(result: FontTextPixels):<> FontTextReadOf(SPAN_PX_MAX)
