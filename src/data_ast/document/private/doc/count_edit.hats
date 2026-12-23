implement lines_apply_edit(d, at, oldlen, newlen) =
    case+ d of
    | @DOC(s) => let
            prval () = gap_bounds(s.gap)
            val () =
                if lines_count(s.lines) = 0 then
                    lines_of_text(s.lines, s.gap)
                else
                    lines_follow_edit(s.lines, s.gap, s.reports, at, oldlen, newlen)
        in
            fold@(d)
        end

fn node_get{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<!ntm> NodeRec(n) =
    case+ d of
    | @DOC(s) => let
            val row = nodes_get(s.nodes, i)
        in
            fold@(d);
            row
        end

fn node_set{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i), row: NodeRec(n)):<!ntm,!wrt> void =
    case+ d of
    | @DOC(s) => let
            val () = nodes_set(s.nodes, i, row)
        in
            fold@(d)
        end

implement kind_of(n) =
    case+ n of
    | 1 => KPara
    | 2 => KH1
    | 3 => KH2
    | 4 => KH3
    | 5 => KH4
    | 6 => KH5
    | 7 => KH6
    | 8 => KUl
    | 9 => KOl
    | 10 => KLi
    | 11 => KQuote
    | 12 => KCode
    | 13 => KHr
    | 14 => KTable
    | 15 => KText
    | 16 => KWiki
    | 17 => KEmbed
    | 18 => KTag
    | 19 => KTask
    | 20 => KFn
    | 21 => KFndef
    | 22 => KHigh
    | 23 => KMath
    | 24 => KMathb
    | 25 => KFm
    | 26 => KImage
    | 27 => KTd
    | 28 => KBold
    | 29 => KItalic
    | 30 => KStrike
    | 31 => KLink
    | 32 => KMark
    | 33 => KRaw
    | 34 => KInfo
    | 35 => KEscape
    | 36 => KCodeSpan
    | 37 => KUrl
    | 38 => KHtmlBlock
    | 39 => KHtmlInline
    | 40 => KBreak
    | 41 => KComment
    | 42 => KBlockId
    | 43 => KCallout
    | 44 => KCalloutHead
    | 45 => KTableRow
    | 46 => KTableCell
    | 47 => KTableDelim
    | 48 => KLinkDest
    | 49 => KLinkTitle
    | 50 => KWikiTarget
    | 51 => KWikiHeading
    | 52 => KWikiBlock
    | 53 => KWikiAlias
    | 54 => KFnInline
    | 55 => KMathBlock
    | 90 => KDirective
    | _ => KNone
