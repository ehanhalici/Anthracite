staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/mem_bytes.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/script/script_types.sats"
staload "data_text/line_break/line_types.sats"

(* Pure paragraph analysis. No font selection, GSUB/GPOS, pixel layout,
   filesystem access, GPU calls or AST coordinates occur in this layer. *)
fun native_text_analyze{l:nat}(
    assets: !NativeTextAssets,
    source: !Buf,
    length: int(l),
    direction: ParagraphDirection
):<1> NativeAnalysisRead
fun native_text_analysis_count{n:nat}(a: !NativeTextAnalysisOf(n)):<> [4 * n <= SZ_MAX] int(n)
fun native_text_analysis_level{n,i:nat | i < n}(
    a: !NativeTextAnalysisOf(n),
    index: int(i)
):<1> BidiLevel
(* The resolved script of scalar index; 0 outside the stored codes. *)
fun native_text_analysis_script{i:int}(a: !NativeTextAnalysis, index: int(i)):<1> ScriptCode
(* The same for an index proven below the scalar count: no parse of the index. *)
fun native_text_analysis_script_at{n,i:nat | i < n}(
    a: !NativeTextAnalysisOf(n),
    index: int(i)
):<1> ScriptCode
(* Boundary flag before scalar i, for 0 <= i <= n (n is the end of the text, always a boundary). *)
fun native_text_analysis_grapheme_at{n,i:nat | i <= n}(
    a: !NativeTextAnalysisOf(n),
    index: int(i)
):<1> bool
fun native_text_analysis_break{n,i:nat | i <= n}(
    a: !NativeTextAnalysisOf(n),
    index: int(i)
):<1> LineBreak
fun native_text_analysis_dispose(a: NativeTextAnalysis):<1> void
(* An EGC-aligned window inside one resolved paragraph. Source offsets become
   window-local; bidi levels/base and resolved scripts are inherited. A range that is no such window
   (it starts before the text, ends past it or before its start) is refused (AnalysisSpan), and so is one
   whose scalars do not follow its first in the source (AnalysisOffsets). No new
   decoding/normalization errors are introduced by copying normalized scalars. *)
fun native_text_analysis_window(
    a: !NativeTextAnalysis,
    start: ParagraphOffset,
    finish: ParagraphOffset
):<1> NativeAnalysisRead
fun native_text_analysis_memory_bytes(a: !NativeTextAnalysis):<> MemBytes
