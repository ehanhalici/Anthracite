staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

(* Remaining reference work is a numeric capacity, not a processing mode. *)
fun ot_layout_charge{c:int}(remaining: &WorkLeft >> WorkLeft, count: int(c)):<!wrt> bool
fun ot_language_work{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    features: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError)
fun ot_features_work{n:nat}(
    b: !BufN(n),
    info: &OtLayoutInfo,
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError)
fun ot_scripts_work{n:nat}(
    b: !BufN(n),
    info: &OtLayoutInfo,
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError)
fun ot_lookups_work{kind:int}{n:nat}(
    b: !BufN(n),
    info: &OtLayoutInfo,
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities,
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError)
(* The same over the image while the table is parsed (every read a proven index): the lookup list of
   the table and its count. *)
fun ot_lookups_work_n{kind:int}{n,lo,ll,lc:nat | lo + ll <= n; lc <= 65535}(
    b: !BufN(n),
    lookups: OtSpanAt(lo, ll),
    count: int(lc),
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities,
    remaining: &WorkLeft >> WorkLeft
):<1> OtLookupsWork(ll, lc)
(* The feature list of the table: done only when the list's rows lie inside it. *)
fun ot_features_work_n
    {n:nat}
    {so,sl,ro,rl,rh,rc,fo,fl,fh,fc,lo,ll,lc:nat |
        so + sl <= n;
        ro + rl <= n;
        rh <= rl;
        rh <= 4;
        rc <= 65535;
        fo + fl <= n;
        fh <= fl;
        fh <= 4;
        fc <= 65535;
        lo + ll <= n;
        lc <= 65535
    }
(
    b: !BufN(n),
    info: OtLayoutInfoAt(n, so, sl, ro, rl, rh, rc, fo, fl, fh, fc, lo, ll, lc),
    remaining: &WorkLeft >> WorkLeft
):<1> OtRecordsWork(fl, fh, fc)
(* The script list of the table and its feature count: done only when the list's rows lie inside it. *)
fun ot_scripts_work_n{n,o,l,h,c:nat | o + l <= n; h <= 4; c <= 65535}(
    b: !BufN(n),
    scripts: OtRecordsAt(o, l, h, c),
    features: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> OtRecordsWork(l, h, c)
fun ot_language_work_n{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    features: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError)
(* The same for a language system whose head lies inside its span (LanguagePresent). *)
fun ot_language_present_work_n{n,o,l:nat | o + l <= n; 6 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    features: natLte(65535),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError)
