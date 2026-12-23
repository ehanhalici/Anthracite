staload "mem.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "search/literal/literal_work.sats"

macdef SEARCH_CASE_MAGIC = 0x53434D50
macdef SEARCH_CASE_VERSION = 1
macdef SEARCH_CASE_HEADER_WORDS = 3
macdef SEARCH_CASE_ENTRY_WORDS = 2
macdef SEARCH_CASE_HEADER_MAGIC = 0
macdef SEARCH_CASE_HEADER_VERSION = 1
macdef SEARCH_CASE_HEADER_COUNT = 2
macdef SEARCH_CASE_LOOKUP_BITS = 32
macdef SEARCH_CASE_LIMIT_BYTES = 1048576
macdef SEARCH_CASE_FIELD_SCALAR = 0
macdef SEARCH_CASE_FIELD_REPRESENTATIVE = 1
macdef LITERAL_RANGE_WORDS = 2
macdef LITERAL_RANGE_START = 0
macdef LITERAL_RANGE_FINISH = 1
macdef LITERAL_SOURCE_LIMIT_BYTES = 16777216
macdef LITERAL_QUERY_LIMIT_BYTES = 4096
macdef LITERAL_MATCH_LIMIT = 4096

(* LITERAL_MATCH_LIMIT as a static number. *)
stadef LITERAL_MATCHES = 4096

(* A folded scalar takes at most 4 bytes, so a query within LITERAL_QUERY_LIMIT_BYTES folds to
   at most 4 times as many bytes. *)
macdef LITERAL_FOLDED_QUERY_LIMIT_BYTES = 16384

stadef LITERAL_FOLDED_QUERY_LIMIT = 16384

(* The case table, the folded query (m bytes inside its capacity q) and the
   KMP failure words (4*m bytes inside f): all bounds are checked once when the
   pattern is built. *)
datavtype LiteralPattern =
    {q,m,f:nat | m <= q; 4 * m <= f; q <= SZ_MAX; f <= SZ_MAX} LiteralPattern of (
        LiteralTable,
        BufN(q),
        int(m),
        BufN(f)
    )

(* CaseMapBroken: the bytes that were read are no case map (the caller logs it: case_map_log);
   CaseMapSound: they are one, or none were read. *)
datatype CaseMapState =
    | CaseMapSound
    | CaseMapBroken

vtypedef PatternMade = @(Option_vt(LiteralPattern), CaseMapState)

(* A pattern is compiled from the query and the case map the shell read: the request for
   the map (at most SEARCH_CASE_LIMIT_BYTES), none for a query above LITERAL_QUERY_LIMIT_BYTES
   (no pattern); a query whose fold passes LITERAL_FOLDED_QUERY_LIMIT_BYTES gives no pattern
   either (never the case for a query the request accepted). A map that is missing, too large or not a case map gives no pattern. *)
fun literal_pattern_need(query: !Buf, case_map_path: string):<1> Option_vt(Need(nk_file))
fun literal_pattern_from(query: !Buf, map: Answer(nk_file)):<1> PatternMade
fun literal_pattern_free(pattern: LiteralPattern):<1> void
fun literal_pattern_release(pattern: Option_vt(LiteralPattern)):<1> void

(* LiteralSourceTooLarge: the source passes LITERAL_SOURCE_LIMIT_BYTES (a note open in a tab may),
   so nothing in it was searched. *)
datatype LiteralSource =
    | LiteralSearched
    | LiteralSourceTooLarge

typedef LiteralFound(l:int) = @{
    source = LiteralSource,
    count = natLte(l)
}

(* Clears ranges, then collects at most limit matches (none in a source too large). Ranges are
   original UTF8 bytes; overlapping matches are retained. *)
fn literal_collect{l:nat | l <= LITERAL_MATCHES}(
    pattern: !LiteralPattern,
    source: !Buf,
    ranges: &Buf >> _,
    limit: int(l)
):<1> LiteralFound(l)
