staload "foundation/arith.sats"
staload "mem.sats"
staload "data_text/source/text_source.sats"

(* Static TrueType faces; a variable face (fvar) is read at its default instance, its
   variation tables ignored. Parsing owns no GPU resources and never rewrites
   source bytes. Table spans and cmap structures are checked at ingestion. *)
typedef SfntSpan = @{
    offset = int,
    length = int
}

(* A span proven inside the first n bytes of a font image: every read inside it
   is an index the type checker proves, with no run-time check. *)
typedef SfntSpanOf(n:int) = [o,l:nat | o + l <= n] @{
    offset = int(o),
    length = int(l)
}

(* An optional directory table: an absent one is the empty span, a fact of the type (a slot whose
   present is false has offset 0 and length 0), so a length test alone also rejects an absent table. *)
typedef SfntSlotOf(n:int) = [b:bool][o,l:nat | o + l <= n; b || (o == 0 && l == 0)] @{
    present = bool(b),
    offset = int(o),
    length = int(l)
}

datatype SfntTable =
    | TableHead
    | TableHhea
    | TableMaxp
    | TableCmap
    | TableLoca
    | TableGlyf
    | TableHmtx
    | TableKern
    | TableGsub
    | TableGpos
    | TableGdef
    | TableCff

datavtype SfntOptional =
      NoSfntTable
    | HasSfntTable of SfntSpan

datatype SfntCmapKind =
      CmapSegmented
    | CmapGrouped

(* The selected character map subtable. segs counts the format-4 segments (their four
   arrays end at 16 + 8*segs), groups the format-12 groups (16 + 12*groups); the count of
   the other format is 0. Both bounds are facts of the type, proven once at ingestion. *)
typedef SfntCmapOf(n:int) = [o,l,s,g:nat |
    o + l <= n;
    (s == 0 || 16 + 8 * s <= l);
    (g == 0 || 16 + 12 * g <= l)
] @{
    kind = SfntCmapKind,
    offset = int(o),
    length = int(l),
    segs = int(s),
    groups = int(g)
}

datatype SfntOutlineKind =
      OutlineTrueType
    | OutlineCff

datatype SfntErrorKind =
      SfntReadError
    | SfntDirectoryError
    | SfntContainerError
    | SfntOutlineError
    | SfntMetricsError
    | SfntCharacterMapError
    | SfntLocationsError

(* What the parse noticed beyond its verdict, as data: the shell prints the log line of each
   (core_runtime/font_files). *)
datatype SfntNote =
      SfntNoteNone
    | SfntNoteDirectoryHeaderOutsideFile
    | SfntNoteDirectoryInvalid
    | SfntNoteTtcTableDataSize
    | SfntNoteTtcStandaloneOverflow

(* Whether a face was bound to the bytes it is read under, as data: the shell prints the log line
   of a mismatch (core_runtime/font_files). *)
datatype SfntBind =
      SfntBindAccepted
    | SfntBindImageLengthMismatch

typedef SfntError = @{
    kind = SfntErrorKind,
    code = int,
    note = SfntNote
}

macdef SfntIo(code) = @{kind = SfntReadError(), code = ,(code), note = SfntNoteNone()}
macdef SfntDirectory() = @{kind = SfntDirectoryError(), code = 0, note = SfntNoteNone()}
macdef SfntDirectoryNoted(note) = @{kind = SfntDirectoryError(), code = 0, note = ,(note)}
macdef SfntContainer() = @{kind = SfntContainerError(), code = 0, note = SfntNoteNone()}
macdef SfntOutline() = @{kind = SfntOutlineError(), code = 0, note = SfntNoteNone()}
macdef SfntMetrics() = @{kind = SfntMetricsError(), code = 0, note = SfntNoteNone()}
macdef SfntCharacterMap() = @{kind = SfntCharacterMapError(), code = 0, note = SfntNoteNone()}
macdef SfntLocations() = @{kind = SfntLocationsError(), code = 0, note = SfntNoteNone()}

(* The parsed face of an image of n bytes (image = n, the length it was parsed at). Every span lies inside the image; hmtx holds
   the hmetrics long metrics and the glyphs - hmetrics trailing bearings; loca_entries is
   glyphs + 1 for a TrueType outline and 0 for CFF (the glyph locations themselves are decoded
   into SfntLoca). These are the facts the lookups read under, so they need no check. *)
typedef SfntInfoOf(n:int) = [g,m,ho,hl,lo,ll,e,go,gl,co,cl:nat |
    n <= SZ_MAX;
    g <= 65535;
    m <= g;
    (m > 0 || g == 0);
    ho + hl <= n;
    4 * m + 2 * (g - m) <= hl;
    lo + ll <= n;
    (e == 0 || e == g + 1);
    go + gl <= n;
    co + cl <= n
] @{
    image = int(n),
    tables = int,
    units = int,
    ascender = int,
    descender = int,
    line_gap = int,
    glyphs = int(g),
    hmetrics = int(m),
    loca_entries = int(e),
    outline = SfntOutlineKind,
    glyf = @{offset = int(go), length = int(gl)},
    loca = @{offset = int(lo), length = int(ll)},
    cff = @{offset = int(co), length = int(cl)},
    hmtx = @{offset = int(ho), length = int(hl)},
    cmap = SfntCmapOf(n),
    head = SfntSlotOf(n),
    hhea = SfntSlotOf(n),
    maxp = SfntSlotOf(n),
    cmap_table = SfntSlotOf(n),
    kern = SfntSlotOf(n),
    gsub = SfntSlotOf(n),
    gpos = SfntSlotOf(n),
    gdef = SfntSlotOf(n)
}

(* The face of some image: the link to the bytes is re-established once per lookup by
   sfnt_info_bind, one comparison of the image length (a face used with other bytes finds
   nothing). *)
typedef SfntInfo = [n:nat] SfntInfoOf(n)

(* The CFF context of a face: its table and the INDEX/DICT positions, validated once at ingestion
   (-1 for an absent one). The positions are typed integers of unknown value; every query compares
   them again with the image it reads (a context built on other bytes finds nothing). *)
typedef SfntCffContext = [co,cl,cs,gs,ls,fa,fs:int] @{
    valid = bool,
    cff = @{offset = int(co), length = int(cl)},
    charstrings = int(cs),
    gsubrs = int(gs),
    lsubrs = int(ls),
    fdarray = int(fa),
    fdselect = int(fs)
}

(* A CFF item of the face's image: the span is proven inside the image of image bytes, so the
   reads of its bytes are proven indices; an absent item (present false) is the empty span. *)
typedef SfntWindowSlot = [b:bool][n,o,l:nat | o + l <= n; b || (o == 0 && l == 0)] @{
    present = bool(b),
    image = int(n),
    offset = int(o),
    length = int(l)
}

(* The subroutine INDEX positions of one glyph (-1 for none) inside the first lim bytes of an image
   of image bytes: a call binds them to the bytes it reads by one comparison of the image length. *)
typedef SfntCffSubrs = [n,l:nat | l <= n][gp,lp:int] @{
    image = int(n),
    lim = int(l),
    globals = int(gp),
    locals = int(lp)
}

(* The glyf spans of the glyphs of a face, one per glyph, decoded once from loca when the face is
   parsed: element k is the span of glyph k proven inside the image of image bytes, so a lookup
   reads it without a check. glyf is where the glyf table starts (the place of an empty glyph). A
   face without loca (CFF, or no face) has none. *)
datavtype SfntLoca =
      SfntNoLoca
    | {m,go,c:nat | go <= m}{l:addr} SfntLocaOf of (
          int(m),
          int(go),
          arrayptr(SfntSpanOf(m), l, c),
          int(c)
      )

fun sfnt_loca_free(loca: SfntLoca): void

datavtype SfntParsed =
      ValidSfnt of (SfntInfo, SfntLoca)
    | InvalidSfnt of SfntError

typedef SfntMetadata = @{
    present = bool,
    info = SfntInfo
}

fun sfnt_metadata_empty(): SfntMetadata

datavtype SfntFace =
    SfntFace of (Buf, SfntInfo, SfntLoca)

datavtype SfntLoaded =
      LoadedSfnt of SfntFace
    | RejectedSfnt of SfntError

typedef GlyphMetrics = @{
    advance = int,
    bearing = int
}

(* Proven big-endian readers of an indexed image: the offset is a static fact, so a
   read has no run-time check and no absent result. sfnt_u32 answers ~1 only for a
   word with its top bit set, outside the supported signed offset domain. *)
fun sfnt_u16{n,o:nat | o + 2 <= n}(b: !BufN(n), o: int(o)): [r:nat | r <= 65535] int(r)
fun sfnt_s16{n,o:nat | o + 2 <= n}(b: !BufN(n), o: int(o)): [r:int | r >= ~32768; r <= 32767] int(r)
fun sfnt_u32{n,o:nat | o + 4 <= n}(
    b: !BufN(n),
    o: int(o)
): [r:int | r >= ~1; r <= 2147483647] int(r)
(* The same readers for an offset below SZ_MAX, whose sums add without a check: the proven twins of
   the three above, which stay for the callers that carry no such bound. *)
fun sfnt_u16_at{n,o:nat | o + 2 <= n; o + 2 <= SZ_MAX}(
    b: !BufN(n),
    o: int(o)
): [r:nat | r <= 65535] int(r)
fun sfnt_s16_at{n,o:nat | o + 2 <= n; o + 2 <= SZ_MAX}(
    b: !BufN(n),
    o: int(o)
): [r:int | r >= ~32768; r <= 32767] int(r)
fun sfnt_u32_at{n,o:nat | o + 4 <= n; o + 4 <= SZ_MAX}(
    b: !BufN(n),
    o: int(o)
): [r:int | r >= ~1; r <= 2147483647] int(r)

(* Checked readers for consumers that still hold the image as an unindexed Buf: a read that is
   not inside the file is reported, never read: sfnt_be16 and sfnt_be32 answer ~1 (like the 32-bit
   domain rejection). *)
fun sfnt_be16(b: !Buf, offset: int): [r:int | r >= ~1; r <= 65535] int(r)
fun sfnt_be32(b: !Buf, offset: int): [r:int | r >= ~1; r <= 2147483647] int(r)
(* The four ASCII bytes of the table tag as a big-endian word. *)
fun sfnt_table_code(table: SfntTable): [c:nat] int(c)
(* A directory table of the parsed face: no byte is read, the span was proven at ingestion.
   A face with tables = 0 exposes none. *)
fun sfnt_info_table(info: SfntInfo, table: SfntTable): SfntOptional
(* The directory slot of a face bound to an image of m bytes: no byte is read, the slot was
   proven inside the image at ingestion. A hidden directory (tables = 0) has every slot absent. *)
fun sfnt_info_slot{m:nat}(info: SfntInfoOf(m), table: SfntTable): SfntSlotOf(m)
(* Parses the image in place; its bytes are indexed for the parse and the buffer is
   handed back unchanged. *)
fun sfnt_parse(b: &Buf): SfntParsed
(* Takes ownership of the whole file image; the face owns it on success. *)
fun sfnt_open_buffer(b: Buf): SfntLoaded
(* The face of a file as the reader delivered it (src/os text_file_read): a reader error is SfntIo. *)
fun sfnt_open_read(input: TextFileResult): SfntLoaded
(* The same two, the note of a standalone TTC face that was refused written to note (the face
   is then opened from the file as it is). *)
fun sfnt_open_buffer_noted(b: Buf, note: &SfntNote): SfntLoaded
fun sfnt_open_read_noted(input: TextFileResult, note: &SfntNote): SfntLoaded
fun sfnt_dispose(face: SfntFace): void
fun sfnt_info(face: !SfntFace): SfntInfo
(* The face read under the image of m bytes. A face parsed at another length (never one
   parsed from these bytes) is rejected: the answer is the empty face of the image (no glyphs,
   no tables), so lookups find nothing, never a stray byte. Nothing is printed. *)
fun sfnt_info_bind{m:nat | m <= SZ_MAX}(info: SfntInfo, m: int(m)): SfntInfoOf(m)
fun sfnt_info_empty{m:nat | m <= SZ_MAX}(m: int(m)): SfntInfoOf(m)
(* The glyph id of scalar cp, 0 (the missing glyph) when the cmap has none or cp is no scalar.
   The face is one of the first m bytes (its length) of an owner of capacity n. A glyph word the
   bytes place outside the subtable (bytes other than the parsed ones) is glyph 0, as data. *)
fun sfnt_map_n{n,m:nat | m <= n}(b: !BufN(n), info: SfntInfoOf(m), cp: int): [g:nat] int(g)
(* The direct map of a face: the glyph of each scalar of U+0000..U+024F then U+0600..U+06FF (848 entries of 4 bytes),
   filled once from the face's cmap when it is installed. sfnt_map_direct answers exactly sfnt_map_n: the entry for a
   scalar of those ranges, sfnt_map_n for every other. *)
fun sfnt_direct_fill_buf(d: !BufN(3392), b: !Buf, info: SfntInfo): void
(* The same, and how the face was bound to its bytes (an installed face's pair is formed here: every
   later lookup of it binds the same two lengths). A mismatched face fills the map of the empty face. *)
fun sfnt_direct_fill_bound(d: !BufN(3392), b: !Buf, info: SfntInfo): SfntBind
fun sfnt_map_direct{n,m,c:nat | m <= n}(
    d: !BufN(3392),
    b: !BufN(n),
    info: SfntInfoOf(m),
    cp: int(c)
): [g:nat] int(g)
fun sfnt_metrics_n{n,m:nat | m <= n}(b: !BufN(n), info: SfntInfoOf(m), gid: int): GlyphMetrics

(* A span with the length of the image it was proven in: a reader of the glyph bytes proves
   its offsets against image, and compares that length with the bytes it reads (one comparison). *)
typedef SfntWindow = [n,o,l:nat | o + l <= n] @{
    image = int(n),
    offset = int(o),
    length = int(l)
}

(* The lookups of a face over the image variable that holds it: the image is indexed for
   the lookup and the face bound to it by one comparison (sfnt_info_bind). *)
fun sfnt_map_in(b: &Buf, info: SfntInfo, cp: int): [g:nat] int(g)
fun sfnt_metrics_in{g:nat}(b: &Buf, info: SfntInfo, gid: int(g)): GlyphMetrics
(* The glyf bytes of glyph gid of a TrueType face, read from its decoded locations: the span is
   proven inside the image, so every read of the glyph is a proven index. An id outside the face
   has the empty span at glyf; a face without loca, or one of other bytes (its image length is
   compared with that of b once), the empty span at 0. *)
fun sfnt_glyph_window_in{g:nat}(b: !Buf, loca: !SfntLoca, gid: int(g)): SfntWindow
(* The same lookups over a borrowed image: indexed for the lookup, the face bound to it by one
   comparison (a face of other bytes finds nothing), then the proven readers. *)
fun sfnt_map(b: !Buf, info: SfntInfo, cp: int): [g:nat] int(g)
fun sfnt_metrics(b: !Buf, info: SfntInfo, gid: int): GlyphMetrics
fun sfnt_glyph(face: !SfntFace, cp: int): [g:nat] int(g)
fun sfnt_glyph_metrics(face: !SfntFace, gid: int): GlyphMetrics

fun sfnt_cff_context_empty(): SfntCffContext
(* The context of the CFF table of the face over its image (the face is bound to the bytes by
   one length comparison; a mismatched face has no table). *)
fun sfnt_cff_context(b: &Buf, info: SfntInfo): SfntCffContext
fun sfnt_cff_glyph_window{g:nat}(b: &Buf, ctx: SfntCffContext, gid: int(g)): SfntWindowSlot
(* The subroutine INDEXes of glyph gid, found once per glyph (in a CID face through FDSelect and
   the glyph's font dict); none when the context is invalid or holds none. *)
fun sfnt_cff_glyph_subrs{g:nat}(b: &Buf, ctx: SfntCffContext, gid: int(g)): SfntCffSubrs
(* The subroutine a callgsubr / callsubr operand names: the bias is added to the operand here, and
   the window is absent when the biased index lies outside the INDEX. *)
fun sfnt_cff_gsubr{i:int}(b: &Buf, subrs: SfntCffSubrs, operand: int(i)): SfntWindowSlot
fun sfnt_cff_lsubr{i:int}(b: &Buf, subrs: SfntCffSubrs, operand: int(i)): SfntWindowSlot
