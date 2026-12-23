staload "foundation/arith.sats"
staload "mem.sats"
staload "data_text/source/text_source.sats"
staload "effect/need.sats"

(* Static TrueType faces; a variable face (fvar) is read at its default instance, its
   variation tables ignored. Parsing owns no GPU resources and never rewrites
   source bytes. Table spans and cmap structures are checked at ingestion. *)
typedef SfntSpan = @{
    offset = Nat,
    length = Nat
}

(* A 16-bit word of a font file, and a 32-bit one as the readers answer it: ~1 for a word with its top bit
   set, outside the signed domain. *)
typedef SfntU16 = [v:nat | v <= 65535] int(v)
typedef SfntU32 = [v:int | v >= ~1] int(v)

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

(* Why a face was refused: the step that refused it, the door's reason (IngressError,
   effect/need.sats: a read error carries the reader's; bytes that fail a check are
   IngressMalformed) and what the parse noticed. *)
typedef SfntError = @{
    kind = SfntErrorKind,
    cause = IngressError,
    note = SfntNote
}

macdef SfntIo(cause) = @{kind = SfntReadError(), cause = ,(cause), note = SfntNoteNone()}
macdef SfntDirectory() = @{
    kind = SfntDirectoryError(),
    cause = IngressMalformed(),
    note = SfntNoteNone()
}
macdef SfntDirectoryNoted(note) = @{
    kind = SfntDirectoryError(),
    cause = IngressMalformed(),
    note = ,(note)
}
macdef SfntContainer() = @{
    kind = SfntContainerError(),
    cause = IngressMalformed(),
    note = SfntNoteNone()
}
macdef SfntOutline() = @{
    kind = SfntOutlineError(),
    cause = IngressMalformed(),
    note = SfntNoteNone()
}
macdef SfntMetrics() = @{
    kind = SfntMetricsError(),
    cause = IngressMalformed(),
    note = SfntNoteNone()
}
macdef SfntCharacterMap() = @{
    kind = SfntCharacterMapError(),
    cause = IngressMalformed(),
    note = SfntNoteNone()
}
macdef SfntLocations() = @{
    kind = SfntLocationsError(),
    cause = IngressMalformed(),
    note = SfntNoteNone()
}

(* A face's units per em: the head table's value is read as 16 .. 16384 (anything else rejects the face), so a
   parsed face carries 16 <= u (SfntFaceUnits); the empty face (sfnt_info_empty) states 16, and the font's
   getters answer 0 for an absent face (SfntUnits). The vertical metrics ascender, descender and line_gap are
   the hhea int16 words. *)
typedef SfntUnits = [u:nat | u <= 16384] int(u)
typedef SfntFaceUnits = [u:int | 16 <= u; u <= 16384] int(u)
typedef SfntMetric = [v:int | v >= ~32768; v <= 32767] int(v)

(* The parsed face of an image of n bytes (image = n, the length it was parsed at). Every span lies inside the image; hmtx holds
   the hmetrics long metrics and the glyphs - hmetrics trailing bearings; loca_entries is
   glyphs + 1 for a TrueType outline and 0 for CFF (the glyph locations themselves are decoded
   into SfntLoca). These are the facts the lookups read under, so they need no check. *)
typedef SfntInfoOf(n:int) = [g,m,ho,hl,lo,ll,e,go,gl,co,cl,u:nat][a,d,k:int |
    n <= SZ_MAX;
    16 <= u;
    u <= 16384;
    a >= ~32768;
    a <= 32767;
    d >= ~32768;
    d <= 32767;
    k >= ~32768;
    k <= 32767;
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
    tables = SfntU16,
    units = int(u),
    ascender = int(a),
    descender = int(d),
    line_gap = int(k),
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

(* How a CFF face finds a glyph's font dictionary: the top one is the only one, or FDSelect names it. *)
datatype SfntCffKeying =
      CffNameKeyed
    | CffCidKeyed

(* The FontMatrix entries over one glyph: the top dictionary's and, in a CID face, the one of the
   glyph's font dictionary. A slot starts at the entry's first operand (it holds six at least) and
   ends with its dictionary; it is absent where the dictionary states no matrix. *)
typedef SfntCffMatrixSlot = [b:bool][n,o,l:nat | o + l <= n; l <= SZ_MAX] @{
    present = bool(b),
    image = int(n),
    offset = int(o),
    length = int(l)
}

typedef SfntCffMatrices = @{
    top = SfntCffMatrixSlot,
    keying = SfntCffKeying,
    sub = SfntCffMatrixSlot
}

typedef SfntCffOperandOf(p:int,l:int) = [q,v:int | p < q; q <= l] @{
    next = int(q),
    value = int(v)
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

fun sfnt_loca_free(loca: SfntLoca):<1> void

(* The character map of a face decoded into typed rows (once, when its direct map is filled), so a
   lookup is a search over rows with no byte read and no check. A format-4 segment maps start .. finish
   by delta, or (base >= 0) through the glyph words base .. base + (finish - start) of the word row,
   which holds t words; a format-12 group maps start .. finish to first .. first + (finish - start),
   every one a glyph id below 65536. *)
typedef SfntCmapSeg(t:int) = [e,st,d:nat | st <= e; e <= 65535; d <= 65535][bs:int |
    bs == ~1 || (bs >= 0 && bs + (e - st) < t)
] @{
    finish = int(e),
    start = int(st),
    delta = int(d),
    base = int(bs)
}

typedef SfntCmapGroup = [st,e,f:nat | st <= e; e <= 1114111; f + (e - st) <= 65535] @{
    start = int(st),
    finish = int(e),
    first = int(f)
}

datavtype SfntCmapRows =
      SfntNoCmap
    | {s:pos | s <= SZ_MAX}{t:nat | t <= 65536}{ls,lw:addr} SfntCmap4 of (
          arrayptr(SfntCmapSeg(t), ls, s),
          int(s),
          arrayptr(natLte(65535), lw, t),
          int(t)
      )
    | {g:pos | g <= SZ_MAX}{lg:addr} SfntCmap12 of (arrayptr(SfntCmapGroup, lg, g), int(g))

(* The character map of a face as its lookups use it: the glyphs of U+0000..U+024F then U+0600..U+06FF
   (848 glyph ids, each below 65536, filled from the rows) and the rows for every other scalar. A new one maps
   nothing (every glyph 0) until it is filled. *)
datavtype SfntCharMap =
    {l:addr} SfntCharMap of (arrayptr(natLte(65535), l, 848), SfntCmapRows)

fun sfnt_charmap_make():<1> SfntCharMap
fun sfnt_charmap_free(map: SfntCharMap):<1> void

datavtype SfntParsed =
      ValidSfnt of (SfntInfo, SfntLoca)
    | InvalidSfnt of SfntError

typedef SfntMetadata = @{
    present = bool,
    info = SfntInfo
}

fun sfnt_metadata_empty():<> SfntMetadata

datavtype SfntFace =
    SfntFace of (Buf, SfntInfo, SfntLoca)

datavtype SfntLoaded =
      LoadedSfnt of SfntFace
    | RejectedSfnt of SfntError

(* A glyph's advance width in font units: the hmtx uint16 word (0 for an id outside the face). *)
typedef SfntAdvance = [a:nat | a <= 65535] int(a)

(* A glyph's horizontal metrics: its advance and its left side bearing (an int16 word). *)
typedef GlyphMetrics = @{
    advance = SfntAdvance,
    bearing = SfntMetric
}

(* Proven big-endian readers of an indexed image: the offset is a static fact, so a
   read has no run-time check and no absent result. sfnt_u32 answers ~1 only for a
   word with its top bit set, outside the supported signed offset domain. *)
fun sfnt_u16{n,o:nat | o + 2 <= n}(b: !BufN(n), o: int(o)):<> [r:nat | r <= 65535] int(r)
fun sfnt_s16{n,o:nat | o + 2 <= n}(
    b: !BufN(n),
    o: int(o)
):<> [r:int | r >= ~32768; r <= 32767] int(r)
fun sfnt_u32{n,o:nat | o + 4 <= n}(
    b: !BufN(n),
    o: int(o)
):<> [r:int | r >= ~1; r <= 2147483647] int(r)
(* The same readers for an offset below SZ_MAX, whose sums add without a check: the proven twins of
   the three above, which stay for the callers that carry no such bound. *)
fun sfnt_u16_at{n,o:nat | o + 2 <= n; o + 2 <= SZ_MAX}(
    b: !BufN(n),
    o: int(o)
):<> [r:nat | r <= 65535] int(r)
fun sfnt_s16_at{n,o:nat | o + 2 <= n; o + 2 <= SZ_MAX}(
    b: !BufN(n),
    o: int(o)
):<> [r:int | r >= ~32768; r <= 32767] int(r)
fun sfnt_u32_at{n,o:nat | o + 4 <= n; o + 4 <= SZ_MAX}(
    b: !BufN(n),
    o: int(o)
):<> [r:int | r >= ~1; r <= 2147483647] int(r)

(* The four ASCII bytes of the table tag as a big-endian word. *)
fun sfnt_table_code(table: SfntTable):<> [c:nat] int(c)
(* A directory table of the parsed face: no byte is read, the span was proven at ingestion.
   A face with tables = 0 exposes none. *)
fun sfnt_info_table(info: SfntInfo, table: SfntTable):<1> SfntOptional
(* The directory slot of a face bound to an image of m bytes: no byte is read, the slot was
   proven inside the image at ingestion. A hidden directory (tables = 0) has every slot absent. *)
fun sfnt_info_slot{m:nat}(info: SfntInfoOf(m), table: SfntTable):<1> SfntSlotOf(m)
(* Parses the image in place; its bytes are indexed for the parse and the buffer is
   handed back unchanged. *)
fun sfnt_parse(b: &Buf):<1> SfntParsed
(* The face of a file as the reader delivered it (src/os text_file_read): a reader error is SfntIo. *)
fun sfnt_open_read(input: TextFileResult):<1> SfntLoaded
(* The same two, the note of a standalone TTC face that was refused written to note (the face
   is then opened from the file as it is). *)
fun sfnt_open_buffer_noted(b: Buf, note: &SfntNote):<1> SfntLoaded
fun sfnt_open_read_noted(input: TextFileResult, note: &SfntNote):<1> SfntLoaded
fun sfnt_dispose(face: SfntFace):<1> void
fun sfnt_info(face: !SfntFace):<> SfntInfo
(* The face read under the image of m bytes. A face parsed at another length (never one
   parsed from these bytes) is rejected: the answer is the empty face of the image (no glyphs,
   no tables), so lookups find nothing, never a stray byte. Nothing is printed. *)
fun sfnt_info_bind{m:nat | m <= SZ_MAX}(info: SfntInfo, m: int(m)):<> SfntInfoOf(m)
fun sfnt_info_empty{m:nat | m <= SZ_MAX}(m: int(m)):<> SfntInfoOf(m)
(* The character map of a face filled from its cmap: the subtable is decoded into rows once (the one
   gate of its bytes; a subtable those bytes do not hold maps nothing), then the direct entries from
   the rows. *)
fun sfnt_direct_fill_buf(d: !SfntCharMap, b: !Buf, info: SfntInfo):<1> void
(* The same, and how the face was bound to its bytes (an installed face's pair is formed here: every
   later lookup of it reads the map so filled). A mismatched face fills the map of the empty face. *)
fun sfnt_direct_fill_bound(d: !SfntCharMap, b: !Buf, info: SfntInfo):<1> SfntBind
(* The glyph id of scalar cp, 0 (the missing glyph) when the cmap has none or cp is no scalar: the
   direct entry for a scalar of its ranges, a search over the rows for every other. *)
fun sfnt_map_direct{c:nat}(d: !SfntCharMap, cp: int(c)):<> natLte(65535)
fun sfnt_metrics_n{n,m:nat | m <= n}(b: !BufN(n), info: SfntInfoOf(m), gid: Int):<> GlyphMetrics

(* A span with the length of the image it was proven in: a reader of the glyph bytes proves
   its offsets against image, and compares that length with the bytes it reads (one comparison). *)
typedef SfntWindow = [n,o,l:nat | o + l <= n] @{
    image = int(n),
    offset = int(o),
    length = int(l)
}

(* The lookups of a face over the image variable that holds it: the image is indexed for
   the lookup and the face bound to it by one comparison (sfnt_info_bind). *)
fun sfnt_metrics_in{g:nat}(b: &Buf, info: SfntInfo, gid: int(g)):<> GlyphMetrics
(* The glyf bytes of glyph gid of a TrueType face, read from its decoded locations: the span is
   proven inside the image, so every read of the glyph is a proven index. An id outside the face
   has the empty span at glyf; a face without loca, or one of other bytes (its image length is
   compared with that of b once), the empty span at 0. *)
fun sfnt_glyph_window_in{g:nat}(b: !Buf, loca: !SfntLoca, gid: int(g)):<> SfntWindow
(* The same lookups over a borrowed image: indexed for the lookup, the face bound to it by one
   comparison (a face of other bytes finds nothing), then the proven readers. *)
fun sfnt_metrics(b: !Buf, info: SfntInfo, gid: Int):<> GlyphMetrics
(* One lookup of a face that keeps no character map (tests, one-off queries): the map is decoded for
   the lookup and released (sfnt_map_direct over an SfntCharMap is the lookup of a kept one). *)
fun sfnt_map(b: !Buf, info: SfntInfo, cp: Nat):<1> natLte(65535)
fun sfnt_glyph(face: !SfntFace, cp: Nat):<1> natLte(65535)
fun sfnt_glyph_metrics(face: !SfntFace, gid: Int):<> GlyphMetrics

fun sfnt_cff_context_empty():<> SfntCffContext
(* The context of the CFF table of the face over its image (the face is bound to the bytes by
   one length comparison; a mismatched face has no table). *)
fun sfnt_cff_context(b: &Buf, info: SfntInfo):<1> SfntCffContext
fun sfnt_cff_glyph_window{g:nat}(b: &Buf, ctx: SfntCffContext, gid: int(g)):<> SfntWindowSlot
(* The subroutine INDEXes of glyph gid, found once per glyph (in a CID face through FDSelect and
   the glyph's font dict); none when the context is invalid or holds none. *)
fun sfnt_cff_glyph_subrs{g:nat}(b: &Buf, ctx: SfntCffContext, gid: int(g)):<1> SfntCffSubrs
fun sfnt_cff_glyph_matrices{g:nat}(b: &Buf, ctx: SfntCffContext, gid: int(g)):<1> SfntCffMatrices
(* The operand at p of a dictionary entry (l bytes at o of the image): where the next one starts and
   the value of an integer, 0 for a real and for bytes that are no operand. *)
fun sfnt_cff_operand{n,o,l,p:nat | o + l <= n; p < l}(
    b: &Buf,
    image: int(n),
    offset: int(o),
    length: int(l),
    p: int(p)
):<> SfntCffOperandOf(p, l)
(* The subroutine a callgsubr / callsubr operand names: the bias is added to the operand here, and
   the window is absent when the biased index lies outside the INDEX. *)
fun sfnt_cff_gsubr{i:int}(b: &Buf, subrs: SfntCffSubrs, operand: int(i)):<> SfntWindowSlot
fun sfnt_cff_lsubr{i:int}(b: &Buf, subrs: SfntCffSubrs, operand: int(i)):<> SfntWindowSlot
