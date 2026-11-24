staload "mem.sats"
staload "data_text/source/text_source.sats"

(* Static TrueType faces; a variable face (fvar) is read at its default instance, its
   variation tables ignored. Parsing owns no GPU resources and never rewrites
   source bytes. Table spans and cmap structures are checked at ingestion. *)
typedef SfntSpan = @{offset=int, length=int}

datatype SfntTable =
  | TableHead | TableHhea | TableMaxp | TableCmap | TableLoca | TableGlyf
  | TableHmtx | TableKern | TableGsub | TableGpos | TableGdef
  | TableCff

datavtype SfntOptional = NoSfntTable | HasSfntTable of SfntSpan
datatype SfntCmapKind = CmapSegmented | CmapGrouped
typedef SfntCmap = @{kind=SfntCmapKind,span=SfntSpan,count=int}
datatype SfntOutlineKind = OutlineTrueType | OutlineCff

datatype SfntErrorKind = SfntReadError | SfntDirectoryError | SfntContainerError
  | SfntOutlineError | SfntMetricsError | SfntCharacterMapError | SfntLocationsError
typedef SfntError = @{kind=SfntErrorKind,code=int}
macdef SfntIo(code) = @{kind=SfntReadError(),code=,(code)}
macdef SfntDirectory() = @{kind=SfntDirectoryError(),code=0}
macdef SfntContainer() = @{kind=SfntContainerError(),code=0}
macdef SfntOutline() = @{kind=SfntOutlineError(),code=0}
macdef SfntMetrics() = @{kind=SfntMetricsError(),code=0}
macdef SfntCharacterMap() = @{kind=SfntCharacterMapError(),code=0}
macdef SfntLocations() = @{kind=SfntLocationsError(),code=0}

typedef SfntInfo = @{
  tables=int, units=int, ascender=int, descender=int, line_gap=int,
  glyphs=int, hmetrics=int, long_loca=bool, outline=SfntOutlineKind,
  glyf=SfntSpan, loca=SfntSpan, cff=SfntSpan, hmtx=SfntSpan, cmap=SfntCmap
}

typedef SfntCffContext = @{
  valid=bool, cff=SfntSpan,
  charstrings=int, gsubrs=int, lsubrs=int,
  fdarray=int, fdselect=int
}

datavtype SfntParsed = ValidSfnt of SfntInfo | InvalidSfnt of SfntError
typedef SfntMetadata = @{present=bool,info=SfntInfo}
fun sfnt_metadata_empty(): SfntMetadata
datavtype SfntFace = SfntFace of (Buf, SfntInfo)
datavtype SfntLoaded = LoadedSfnt of SfntFace | RejectedSfnt of SfntError

typedef GlyphMetrics = @{advance=int, bearing=int}

(* Byte readers require an already checked containing span. The unsigned
   32-bit reader rejects values beyond the supported signed offset domain.
   A read that is not inside the file is reported, never read: sfnt_be16 and
   sfnt_be32 answer ~1 (like the 32-bit domain rejection) and sfnt_signed16
   answers SFNT_ABSENT16, which no 16-bit value equals. Every other result is
   the value read, so the range is part of the type. *)
macdef SFNT_ABSENT16 = ~32769
fun sfnt_be16(b: !Buf, offset: int): [r:int | r >= ~1; r <= 65535] int(r)
fun sfnt_signed16(b: !Buf, offset: int): [r:int | r >= ~32769; r <= 32767] int(r)
fun sfnt_be32(b: !Buf, offset: int): [r:int | r >= ~1; r <= 2147483647] int(r)
fun sfnt_contains(span: SfntSpan, offset: int, size: int): bool
(* The four ASCII bytes of the table tag as a big-endian word. *)
fun sfnt_table_code(table: SfntTable): [c:nat] int(c)
fun sfnt_table(b: !Buf, count: int, table: SfntTable): SfntOptional
fun sfnt_parse(b: &Buf): SfntParsed
(* Takes ownership of the whole file image; the face owns it on success. *)
fun sfnt_open_buffer(b: Buf): SfntLoaded
(* The face of a file as the reader delivered it (src/os text_file_read): a reader error is SfntIo. *)
fun sfnt_open_read(input: TextFileResult): SfntLoaded
fun sfnt_dispose(face: SfntFace): void
fun sfnt_info(face: !SfntFace): SfntInfo
(* The glyph id of scalar cp, 0 (the missing glyph) when the cmap has none or cp is no scalar; a negative id read
   from a bad cmap is logged and read as 0. *)
fun sfnt_map(b: !Buf, info: SfntInfo, cp: int): [g:nat] int(g)
fun sfnt_metrics(b: !Buf, info: SfntInfo, gid: int): GlyphMetrics
fun sfnt_glyph(face: !SfntFace, cp: int): [g:nat] int(g)
fun sfnt_glyph_metrics(face: !SfntFace, gid: int): GlyphMetrics

fun sfnt_cff_context_empty(): SfntCffContext
fun sfnt_cff_context(b: &Buf, cff: SfntSpan): SfntCffContext
fun sfnt_cff_subr_bias(count: int): [r:int | r >= 107; r <= 32768] int(r)
fun sfnt_cff_glyph_span(b: &Buf, ctx: SfntCffContext, gid: int): SfntOptional
(* The subroutine counts are 0 when the context is invalid or holds none; never negative. *)
fun sfnt_cff_gsubr_count(b: &Buf, ctx: SfntCffContext): [n:nat] int(n)
fun sfnt_cff_gsubr_span(b: &Buf, ctx: SfntCffContext, idx: int): SfntOptional
fun sfnt_cff_lsubr_count(b: &Buf, ctx: SfntCffContext, gid: int): [n:nat] int(n)
fun sfnt_cff_lsubr_span(b: &Buf, ctx: SfntCffContext, gid: int, idx: int): SfntOptional
