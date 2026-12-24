(* Made by tests/win/keyboard_oracle.py, which says what is kept and from where: not written by
   hand. Six bits a character, read by table_rows.hats. *)
stadef NAME_ROWS = 1089

macdef NAME_ROW_COUNT = 1089

stadef NAME_BYTES = 11100

macdef NAME_BYTE_COUNT = 11100

(* Where the name begins in name_text, and its symbol; in the byte order of the names. *)
fn name_values():<> string(8 * NAME_ROWS) = "@@@p@@@@B@@q@@@@D@@r@@@@F@@s@@@@H@@t@@@@J@@u@@@@L@@v@@@@N@@w@@@@P@@x@@@@R@@y@@@@T@@AA@@@\
V@@FC@@@Y@@AC@@@`@@`zA@Aj@@CG@@@q@@nzA@A}@@vzA@ALA@pzA@AXA@rzA@AcA@tzA@AoA@pyO@@~A@qyO@@VB@BC@@@\
bB@dzA@AsB@lzA@AGC@fzA@AXC@hzA@AhC@jzA@AyC@DC@@@DD@@C@@@KD@bzA@AQD@i?O@@WD@j?O@@]D@@O@@@eD@aF@@@\
mD@`Y@@AvD@aY@@A?D@bY@@AHE@cY@@AQE@dY@@AZE@eY@@AcE@fY@@AlE@gY@@AuE@hY@@A~E@iY@@AGF@YW@@@RF@GW@@@\
^F@iW@@@qF@HW@@@|F@lV@@@IG@VW@@@TG@OW@@@_G@oW@@@lG@lW@@@|G@HZ@@AHH@L[@@AYH@nW@@@fH@kW@@@vH@aW@@@\
AI@T[@@AQI@oZ@@A\\I@ZW@@@iI@gW@@@sI@MW@@@~I@AW@@@KJ@TY@@A^J@UY@@AqJ@CW@@@DK@DW@@@VK@FW@@@hK@EW@@@\
~K@gW@@@IL@~Z@@A`L@A[@@ApL@LW@@@|L@XZ@@AGM@cW@@@RM@pW@@@_M@mW@@@oM@iZ@@A|M@NW@@@HN@dW@@@SN@SY@@A\
fN@BW@@@yN@eW@@@EO@fW@@@QO@zZ@@AdO@~Y@@AoO@jY@@A~O@bW@@@IP@?V@@@^P@QW@@@hP@QZ@@AtP@UW@@@?P@SW@@@\
KQ@{V@@@\\Q@qW@@@jQ@TW@@@wQ@rW@@@DR@pY@@A\\R@~}O@@jR@WW@@@uR@`W@@@DS@FZ@@AQS@JW@@@\\S@IW@@@\
nS@PW@@@zS@KW@@@FT@yY@@ART@dZ@@A]T@hW@@@hT@jW@@@sT@R[@@ADU@XW@@@OU@RW@@@[U@EC@@@aU@CC@@@hU@zyO@@\
{U@BA@@@}U@BxA@AGV@H|O@@QV@X}O@@WV@tyO@@iV@k}O@@oV@CA@@@qV@bzO@@tV@ezO@@xV@dzO@@|V@EK@@@FW@FG@@@\
MW@i}O@@TW@e?O@@^W@HG@@@eW@GC@@@nW@FK@@@zW@azO@@}W@K|O@@CX@aBB@AMX@c?O@@WX@d?O@@aX@bBB@AnX@DA@@@\
pX@JxA@AzX@OG@@@AY@??O@@HY@kBB@AQY@T}O@@VY@PG@@@^Y@EA@@@`Y@}N@@@dY@PC@@@hY@wF@@AlY@LO@@@vY@IC@@@\
}Y@xzA@AGZ@LG@@@NZ@JC@@@ZZ@~zA@AkZ@F{A@A?Z@@{A@AP[@B{A@A`[@D{A@Aq[@`BB@Ay[@KC@@@D\\@HC@@@K\\@zzA@A\
Q\\@jN@@@Y\\@W}O@@]\\@JG@@@e\\@[|O@@l\\@PC@@@p\\@|zA@Aw\\@lBB@@@]@b}O@@H]@FA@@@J]@~~O@@M]@G?O@@\
Q]@H?O@@U]@I?O@@Y]@J?O@@]]@K?O@@a]@L?O@@e]@M?O@@i]@N?O@@m]@O?O@@q]@P?O@@u]@?~O@@x]@Q?O@@|]@R?O@@\
@^@S?O@@D^@T?O@@H^@U?O@@L^@V?O@@P^@W?O@@T^@X?O@@X^@Y?O@@\\^@Z?O@@`^@@?O@@c^@[?O@@g^@\\?O@@k^@]?O@@\
o^@^?O@@s^@_?O@@w^@`?O@@{^@A?O@@~^@B?O@@A_@C?O@@D_@D?O@@G_@E?O@@J_@F?O@@M_@cBB@AX_@^xA@Ab_@p[@@A\
j_@q[@@Ar_@r[@@Az_@s[@@AB`@t[@@AJ`@u[@@AR`@v[@@AZ`@w[@@Ab`@x[@@Aj`@y[@@Ar`@L[@@A|`@h}O@@Aa@P{O@@\
Va@GA@@@Xa@UK@@@ba@kJ@@@ia@fG@@Apa@kN@@@ya@XK@@@Eb@W_@@@Ob@D_@@@[b@L_@@@db@Y_@@@pb@V_@@@zb@P_@@@\
Cc@R_@@@Oc@H_@@@[c@w_@@@ec@d_@@@qc@o^@@@@d@l_@@@Id@y_@@@Ud@v_@@@_d@p_@@@hd@r_@@@td@~}O@@Ae@h_@@@\
Me@HA@@@Oe@~}O@@]e@fJ@@@ie@~}O@@we@j}O@@|e@P}O@@Af@aJ@@@If@m?O@@Qf@n?O@@Yf@IA@@@[f@sxO@@mf@pxO@@\
Fg@qxO@@bg@rxO@@pg@txO@@zg@oxO@@Oh@lxO@@dh@mxO@@zh@nxO@@Mi@LxO@@]i@MxO@@ri@FxO@@Bj@GxO@@Qj@~}O@@\
aj@NxO@@pj@OxO@@Dk@`xO@@Qk@BxO@@bk@DxO@@sk@ExO@@Cl@CxO@@Tl@RxO@@el@SxO@@ul@QxO@@Fm@AxO@@Om@bxO@@\
bm@axO@@sm@HxO@@Bn@IxO@@Vn@dxO@@ln@cxO@@@o@exO@@Wo@fxO@@oo@JxO@@~o@KxO@@Rp@kxO@@kp@ixO@@Cq@jxO@@\
\\q@gxO@@pq@hxO@@Er@iJ@@@Or@MC@@@Vr@J{A@A`r@lD@@Agr@NC@@@sr@OC@@@~r@LC@@@Es@H{A@AKs@OO@@@Ss@c}O@@\
Zs@GO@@@bs@eN@@@is@JA@@@ks@lJ@@@ws@KA@@@ys@p~O@@~s@q~O@@Ct@r~O@@Ht@s~O@@Mt@t~O@@Rt@u~O@@Wt@v~O@@\
\\t@w~O@@at@x~O@@ft@y~O@@kt@k~O@@rt@]~O@@{t@n~O@@Fu@_~O@@Pu@o~O@@Zu@Y~O@@bu@\\~O@@iu@M~O@@ru@}~O@@\
{u@Q~O@@Av@R~O@@Gv@S~O@@Mv@T~O@@Sv@U~O@@[v@^~O@@ev@V~O@@mv@j~O@@yv@[~O@@Aw@[~O@@Nw@Z~O@@Yw@Z~O@@\
bw@X~O@@kw@l~O@@xw@@~O@@Ax@m~O@@Mx@I~O@@Tx@W~O@@Zx@SO@@@cx@?{@@@nx@LA@@@px@H?O@@sx@Q?O@@wx@I?O@@\
zx@J?O@@}x@K?O@@@y@L?O@@Cy@M?O@@Fy@N?O@@Iy@O?O@@Ly@P?O@@Oy@EG@@@Vy@T{O@@jy@vxA@Aty@eF@@@{y@fN@@@\
Dz@Q}O@@Iz@J|O@@Rz@dBB@A[z@cF@@@cz@MA@@@ez@@yA@Aoz@g}O@@tz@g?O@@{z@h?O@@B{@eBB@AK{@~}O@@W{@wyO@@\
n{@vyO@@?{@`|O@@I|@NA@@@K|@QG@@@R|@fBB@A\\|@RG@@@c|@QO@@@l|@jBB@Az|@V}O@@?|@R{O@@S}@QC@@@Z}@?}O@@\
c}@OA@@@e}@|NA@@h}@SC@@@o}@_F@@Aw}@L{A@AA~@QG@@AH~@TC@@@T~@P{A@Ae~@X{A@Ay~@R{A@AJ?@T{A@AZ?@V{A@A\
k?@VC@@@v?@UG@@@C@ARC@@@J@AN{A@AP@A`F@@AV@AZ{A@Aa@Ab{A@Ao@A\\{A@Az@A^{A@ADAA`{A@AOAARO@@@WAAXC@@@\
`AAXC@@@gAAUC@@@nAAxyO@@~AAyyO@@NBAPA@@@PBAVyA@AZBAV}O@@dBAU}O@@lBAS|O@@rBAgBB@A}BAz{O@@PCAi{O@@\
`CAj{O@@pCAk{O@@@DAl{O@@PDAm{O@@`DAh{O@@tDAo{O@@FEAp{O@@XEAq{O@@jEAr{O@@|EAs{O@@NFAn{O@@dFA{{O@@\
xFA|{O@@LGAc{O@@YGAf{O@@jGAg{O@@|GAu{O@@JHAv{O@@XHAw{O@@fHAx{O@@tHA}{O@@BIAt{O@@TIAy{O@@gIA`{O@@\
tIAa{O@@BJAb{O@@MJAd{O@@\\JAe{O@@lJAQ{O@@@KAa}O@@FKAU}O@@LKAQA@@@NKARA@@@PKAR?O@@SKA[?O@@WKA\\?O@@\
[KA]?O@@_KA^?O@@cKA_?O@@gKA`?O@@kKAS?O@@nKAT?O@@qKAU?O@@tKAV?O@@wKAW?O@@zKAX?O@@}KAY?O@@@LAZ?O@@\
CLA@G@@@JLAXG@@@QLAcN@@@ZLAf}O@@_LAryO@@qLAM|O@@xLAS}O@@~LAhBB@AHMASA@@@JMAOF@@APMA`yA@AZMAfF@@@\
aMAiF@@@hMAjF@@@qMA^K@@@}MAT|O@@INA`}O@@PNAa?O@@XNAf?O@@cNAb?O@@kNAsyO@@{NAuyO@@MOAf}O@@VOA~}O@@\
bOA`|O@@mOAh}O@@uOAV}O@@APAU}O@@KPAa}O@@[PAi}O@@cPAe}O@@kPAk?O@@sPAl?O@@{PAU|O@@CQATA@@@EQA^C@@@\
KQAI|O@@OQAjyA@AYQAkF@@@`QA^G@@@iQAU{O@@zQA^C@@@@RAlN@@@GRAUA@@@IRAZC@@@PRAd{A@AZRA]K@@@aRA[C@@@\
mRA\\C@@@xRA[G@@@ESAYC@@@LSAf{A@ARSAoF@@AXSAh{A@AcSAp{A@AqSAj{A@A|SAl{A@AFTAn{A@AQTA^O@@@YTAe}O@@\
^TAYO@@@fTAR}O@@iTAYG@@@oTA]O@@@vTAVA@@@xTA????@CUAWA@@@EUABzA@ALUAtE@@AXUADzA@AcUA@zA@AjUAiBB@A\
rUAXA@@@tUAJzA@A~UAYA@@@@VA]C@@@GVAt{A@AQVAvE@@A]VA~NA@@hVAr{A@AoVAv{A@AuVAx{A@A|VAZA@@@~VAoF@@@\
HWAlF@@@OWAnF@@@VWAuF@@A^WAaA@@@`WAaC@@@gWAazA@AqWA?G@@@zWAcG@@@AXAozA@AMXAwzA@A\\XAqzA@AhXAszA@A\
sXAuzA@A?XAbC@@@KYAezA@A\\YAmzA@ApYAgzA@AAZAizA@AQZAkzA@AbZAtB@@@hZAdC@@@sZAfC@@@vZA`C@@@}ZAczA@A\
C[A`O@@@K[Af@@@@U[AqF@@@][Ag@@@@h[AHIB@Aq[AHc@@@}[AeC@@@C\\A^A@@@O\\A~A@@@Z\\Aj@@@@c\\A@A@@@\
f\\AcC@@@m\\AbA@@@o\\ACxA@Ay\\A\\A@@@C]Atk@@@O]A|A@@@S]AuHB@A[]Aeb@@@g]Alb@@@u]Ahb@@@F^Anb@@@\
U^Ajb@@@g^Avg@@@l^A{A@@@v^A}A@@@A_A[A@@@M_A]A@@@Z_AbF@@@`_AfB@@@j_AcA@@@l_AczO@@p_AeK@@@z_AfG@@@\
A`Axj@@@H`A|k@@@N`AwF@@@T`AhG@@@[`AgC@@@d`AfK@@@p`AxB@@@x`AbB@@@}`A`zO@@@aAag@@@MaAsk@@@WaAOo@@@\
^aAlk@@@caAz@@@@iaAAL@@AyaAcL@@ALbA@L@@A\\bAIL@@AkbACL@@A{bAl@@@@AcAKHB@ALcAiB@@@VcAdg@@@YcAng@@@\
gcA[HB@ApcAdB@@@ycAdA@@@{cAKxA@AEdAqk@@@LdAoG@@@SdAAzO@@ZdACzO@@adAEzO@@hdAGzO@@odAKzO@@zdAIzO@@\
AeA@zO@@HeAdyO@@XeAVyO@@feAeyO@@~eAXyO@@MfAQzO@@dfAQyO@@ofAkyO@@?fAiyO@@TgAnyO@@dgAlyO@@xgA`yO@@\
FhAhyO@@WhAgyO@@fhAjyO@@vhARzO@@MiAUyO@@XiAKzO@@kiAZyO@@viA[yO@@CjARyO@@SjAoyO@@ajAeyO@@ljAWyO@@\
{jAYyO@@LkAfyO@@]kABzO@@dkAPyO@@okALzO@@zkAMzO@@ElAayO@@OlAbyO@@YlADzO@@`lAmyO@@slA]yO@@}lASzO@@\
UmAPzO@@bmATyO@@nmAFzO@@umA\\yO@@AnASyO@@RnAdyO@@]nAJzO@@hnA_yO@@~nAJzO@@OoAcyO@@[oASyO@@foAHzO@@\
moA^yO@@?oA}j@@@LpApB@@@SpAhB@@@]pAmk@@@epAej@@@ppAlHB@AzpAwC@@@CqAd@@@@JqAoj@@@ZqA}F@@@fqArk@@@\
sqA~k@@@FrA~c@@@PrAhn@@@ZrAVo@@@crADo@@@mrABo@@@vrApG@@@~rAeA@@@@sAlO@@@JsAiC@@@QsAyzA@A[sAlG@@@\
bsAjC@@@nsA?zA@A?sAG{A@AStAA{A@AdtAC{A@AttAE{A@AEuAkC@@@PuAhC@@@WuA{zA@A]uAHBB@AluAxAB@AzuAHHB@A\
DvAnj@@@MvAcj@@@VvAdj@@@_vAzN@@@gvAij@@@nvA^k@@@}vA_k@@@JwANk@@@WwAOk@@@gwAEHB@ApwAaj@@@xwAjj@@@\
?wAfk@@@RxAgk@@@cxA?N@@@gxA`k@@@xxAak@@@KyAbj@@@SyAjG@@@[yA}@@@@ayApC@@@eyA}zA@AlyAa@@@@syAaB@@@\
~yARJ@@ABzAfA@@@DzA_xA@ANzAxk@@@[zAcg@@@^zA{j@@@fzA\\k@@@zzA[k@@@K{A]k@@@`{Aik@@@t{Ahk@@@F|AEk@@@\
R|Awj@@@]|AEBB@Ak|AuAB@Ax|Auj@@@C}ADBB@AQ}AtAB@A^}A\\HB@Ai}Avc@@@r}AgA@@@t}AuK@@@~}A{J@@@E~AgG@@A\
L~A{N@@@U~AxK@@@a~A`A@@@g~A~@@@@o~A~b@@@@?AkB@@@N?AkB@@@]?A{B@@@l?AkB@@@z?A{B@@@I@BhA@@@K@Bhj@@@\
U@BvJ@@@a@Bnk@@@g@B_s@@@|@Bcb@@@KABog@@@ZABpg@@@iABqg@@@xABrg@@@GBBsg@@@VBBqJ@@@^BBbg@@@aBBmB@@@\
hBBiA@@@jBBmC@@@qBBK{A@A{BBmD@@ABCBnC@@@NCBOc@@@XCBoC@@@cCByJ@@@lCBMc@@@uCBlC@@@|CBI{A@ABDBoO@@@\
JDBNc@@@RDBZc@@@]DB[c@@@fDBBc@@@oDB?b@@@xDB\\c@@@EEBgO@@@MEBuN@@@TEBjA@@@VEB|J@@@bEBJo@@@fEBkA@@@\
hEB~}O@@tEBbN@@@zEBsO@@@CFBbN@@@GFBlA@@@IFBeG@@@PFBYk@@@[FBwxA@AeFBuF@@@lFBvN@@@uFB|j@@@FGB{c@@@\
PGBcn@@@ZGBRk@@@nGBob@@@CHBLk@@@THBjk@@@`HBab@@@lHBZo@@@uHBPk@@@IIBtg@@@OIB\\o@@@XIB|@@@@]IB|b@@@\
kIBeg@@@nIB^c@@@yIB_c@@@CJBmg@@@QJBjg@@@`JBsF@@@hJBmA@@@jJBAyA@AtJBoB@@@{JBwk@@@FKBpk@@@SKBzB@@@\
]KBm@@@@cKBVk@@@kKBuB@@@nKBWC@@@wKBvk@@@CLBuk@@@PLBnA@@@RLBEc@@@XLBqG@@@_LBrG@@@fLBqO@@@oLBIBB@A\
}LByAB@AJMBhg@@@MMB`B@@@ZMBGIB@AfMBIHB@AsMB}b@@@|MBbIB@AINBlB@@@QNBqC@@@XNBc@@@@cNBpZ@@@nNBoA@@@\
pNBsC@@@wNBuI@@A?NBM{A@AIOBRG@@APOBtC@@@\\OBQ{A@AmOBY{A@AAPBS{A@ARPBU{A@AbPBW{A@AsPBvC@@@~PBuG@@@\
KQB}NA@@NQBrF@@@UQBrC@@@\\QBO{A@AbQBaF@@AhQB[{A@AsQBc{A@AARB]{A@ALRB_{A@AVRBa{A@AaRBrO@@@iRBCk@@@\
sRBrj@@@|RB}B@@@DSB|B@@@OSBvj@@@XSBABB@AeSByB@@@qSBpj@@@zSBxC@@@CTBbk@@@RTBek@@@[TBdk@@@mTBck@@@\
}TBjB@@@IUBzB@@@VUBxC@@@]UBuC@@@dUB@o@@@lUB~Q@@@uUBpA@@@wUBWyA@AAVBvB@@@KVBh@@@@UVBi@@@@`VBBHB@A\
qVBoc@@@CWBe@@@@KWBn@@@@RWBwB@@@aWBUk@@@jWB{k@@@~WBk@@@@CXBqB@@@MXBTk@@@ZXBfj@@@eXBqA@@@gXBLo@@@\
lXB?@@@@uXB?B@@@BYBb@@@@KYB`A@@@UYBg@@@@`YBrA@@@bYB`G@@@iYBVc@@@qYBxG@@@xYBsN@@@AZBnB@@@LZB~j@@@\
^ZB}c@@@iZBfn@@@tZBSk@@@I[Bpb@@@_[BMk@@@q[Bkk@@@~[BXo@@@H\\BQk@@@]\\Bug@@@d\\B|o@@@n\\BsA@@@\
p\\BayA@Az\\BvF@@@A]ByF@@@H]BzF@@@Q]BYI@@AW]B~K@@@c]B~}O@@q]BWk@@@y]BgB@@@A^B{@@@@K^BFk@@@X^BGBB@A\
g^BwAB@Au^BJk@@@C_Blj@@@O_BIc@@@\\_B}k@@@o_BFBB@A|_BvAB@AH`Bo@@@@N`B`g@@@[`B`@@@@a`BZHB@Al`B_C@@@\
s`BcB@@@|`BcIB@AEaBtA@@@GaBkyA@AQaB{F@@@XaB~G@@@aaByk@@@kaBzk@@@}aB@c@@@GbBgj@@@QbB~C@@@WbBDk@@@\
dbBtj@@@pbB~B@@@~bBCBB@AMcBsB@@@[cBmHB@AecBdb@@@qcBkb@@@?cBbb@@@NdBgb@@@_dBmb@@@ndBib@@@@eBwg@@@\
EeBIk@@@OeB|N@@@VeBsj@@@`eBBBB@AmeBrB@@@yeBqj@@@CfBuA@@@EfBzC@@@LfBe{A@AVfB}K@@@]fB{C@@@ifB|C@@@\
tfB{G@@@AgByC@@@HgBg{A@ANgBpF@@ATgBi{A@A_gBq{A@AmgBk{A@AxgBm{A@ABhBo{A@AMhB~O@@@UhBFo@@@^hB_A@@@\
ihB]c@@@ohByO@@@whB|c@@@?hBin@@@GiBlg@@@TiBkg@@@biBCo@@@iiBSo@@@qiBNo@@@xiByG@@@~iB}O@@@EjBvA@@@\
GjBAc@@@QjBxg@@@YjBfb@@@gjBig@@@jjBwA@@@ljBCzA@AsjBuE@@A?jBEzA@AJkBAzA@AQkBxA@@@SkBKzA@A]kByA@@@\
_kB}C@@@fkBu{A@ApkBwE@@A|kB?C@@@GlBeB@@@KlBs{A@ARlBw{A@AXlBy{A@A_lBzA@@@alB?F@@@klB|F@@@rlB~F@@@\
ylB@BB@AGmBpAB@ATmBvF@@A"

(* The names, a space after each. *)
fn name_text():<> string(NAME_BYTES) = "0 1 2 3 4 5 6 7 8 9 A AE Aacute Abelowdot Abreve Abreveacute Abrevebelowdot Abrevegrave \
Abrevehook Abrevetilde AccessX_Enable AccessX_Feedback_Enable Acircumflex Acircumflexacute \
Acircumflexbelowdot Acircumflexgrave Acircumflexhook Acircumflextilde Adiaeresis Agrave Ahook \
Alt_L Alt_R Amacron Aogonek Arabic_0 Arabic_1 Arabic_2 Arabic_3 Arabic_4 Arabic_5 Arabic_6 \
Arabic_7 Arabic_8 Arabic_9 Arabic_ain Arabic_alef Arabic_alefmaksura Arabic_beh Arabic_comma \
Arabic_dad Arabic_dal Arabic_damma Arabic_dammatan Arabic_ddal Arabic_farsi_yeh Arabic_fatha \
Arabic_fathatan Arabic_feh Arabic_fullstop Arabic_gaf Arabic_ghain Arabic_ha Arabic_hah \
Arabic_hamza Arabic_hamza_above Arabic_hamza_below Arabic_hamzaonalef Arabic_hamzaonwaw \
Arabic_hamzaonyeh Arabic_hamzaunderalef Arabic_heh Arabic_heh_doachashmee Arabic_heh_goal \
Arabic_jeem Arabic_jeh Arabic_kaf Arabic_kasra Arabic_kasratan Arabic_keheh Arabic_khah \
Arabic_lam Arabic_madda_above Arabic_maddaonalef Arabic_meem Arabic_noon Arabic_noon_ghunna \
Arabic_peh Arabic_percent Arabic_qaf Arabic_question_mark Arabic_ra Arabic_rreh Arabic_sad \
Arabic_seen Arabic_semicolon Arabic_shadda Arabic_sheen Arabic_sukun Arabic_superscript_alef \
Arabic_switch Arabic_tah Arabic_tatweel Arabic_tcheh Arabic_teh Arabic_tehmarbuta Arabic_thal \
Arabic_theh Arabic_tteh Arabic_veh Arabic_waw Arabic_yeh Arabic_yeh_baree Arabic_zah Arabic_zain \
Aring Atilde AudibleBell_Enable B Babovedot BackSpace Begin BounceKeys_Enable Break C CH C_H C_h \
Cabovedot Cacute Cancel Caps_Lock Ccaron Ccedilla Ccircumflex Ch Clear ColonSign Control_L \
Control_R CruzeiroSign D Dabovedot Dcaron Delete DongSign Down Dstroke E ENG ETH EZH Eabovedot \
Eacute Ebelowdot Ecaron Ecircumflex Ecircumflexacute Ecircumflexbelowdot Ecircumflexgrave \
Ecircumflexhook Ecircumflextilde EcuSign Ediaeresis Egrave Ehook Emacron End Eogonek Escape Eth \
Etilde EuroSign Execute F F1 F10 F11 F12 F13 F14 F15 F16 F17 F18 F19 F2 F20 F21 F22 F23 F24 F25 \
F26 F27 F28 F29 F3 F30 F31 F32 F33 F34 F35 F4 F5 F6 F7 F8 F9 FFrancSign Fabovedot Farsi_0 Farsi_1 \
Farsi_2 Farsi_3 Farsi_4 Farsi_5 Farsi_6 Farsi_7 Farsi_8 Farsi_9 Farsi_yeh Find \
First_Virtual_Screen G Gabovedot Gbreve Gcaron Gcedilla Gcircumflex Greek_CHI Greek_DELTA \
Greek_MU Greek_OMEGA Greek_PHI Greek_PI Greek_SIGMA Greek_THETA Greek_chi Greek_delta \
Greek_horizbar Greek_mu Greek_omega Greek_phi Greek_pi Greek_sigma Greek_switch Greek_theta H \
Hangul_switch Hcircumflex Hebrew_switch Help Home Hstroke Hyper_L Hyper_R I ISO_Center_Object \
ISO_Continuous_Underline ISO_Discontinuous_Underline ISO_Emphasize ISO_Enter ISO_Fast_Cursor_Down \
ISO_Fast_Cursor_Left ISO_Fast_Cursor_Right ISO_Fast_Cursor_Up ISO_First_Group \
ISO_First_Group_Lock ISO_Group_Latch ISO_Group_Lock ISO_Group_Shift ISO_Last_Group \
ISO_Last_Group_Lock ISO_Left_Tab ISO_Level2_Latch ISO_Level3_Latch ISO_Level3_Lock \
ISO_Level3_Shift ISO_Level5_Latch ISO_Level5_Lock ISO_Level5_Shift ISO_Lock ISO_Move_Line_Down \
ISO_Move_Line_Up ISO_Next_Group ISO_Next_Group_Lock ISO_Partial_Line_Down ISO_Partial_Line_Up \
ISO_Partial_Space_Left ISO_Partial_Space_Right ISO_Prev_Group ISO_Prev_Group_Lock \
ISO_Release_Both_Margins ISO_Release_Margin_Left ISO_Release_Margin_Right ISO_Set_Margin_Left \
ISO_Set_Margin_Right Iabovedot Iacute Ibelowdot Ibreve Icircumflex Idiaeresis Igrave Ihook \
Imacron Insert Iogonek Itilde J Jcircumflex K KP_0 KP_1 KP_2 KP_3 KP_4 KP_5 KP_6 KP_7 KP_8 KP_9 \
KP_Add KP_Begin KP_Decimal KP_Delete KP_Divide KP_Down KP_End KP_Enter KP_Equal KP_F1 KP_F2 KP_F3 \
KP_F4 KP_Home KP_Insert KP_Left KP_Multiply KP_Next KP_Page_Down KP_Page_Up KP_Prior KP_Right \
KP_Separator KP_Space KP_Subtract KP_Tab KP_Up Kcedilla Korean_Won L L1 L10 L2 L3 L4 L5 L6 L7 L8 \
L9 Lacute Last_Virtual_Screen Lbelowdot Lcaron Lcedilla Left Linefeed LiraSign Lstroke M \
Mabovedot Menu Meta_L Meta_R MillSign Mode_switch MouseKeys_Accel_Enable MouseKeys_Enable \
Multi_key N Nacute NairaSign Ncaron Ncedilla NewSheqelSign Next Next_Virtual_Screen Ntilde \
Num_Lock O OE Oacute Obarred Obelowdot Ocaron Ocircumflex Ocircumflexacute Ocircumflexbelowdot \
Ocircumflexgrave Ocircumflexhook Ocircumflextilde Odiaeresis Odoubleacute Ograve Ohook Ohorn \
Ohornacute Ohornbelowdot Ohorngrave Ohornhook Ohorntilde Omacron Ooblique Oslash Otilde \
Overlay1_Enable Overlay2_Enable P Pabovedot Page_Down Page_Up Pause PesetaSign Pointer_Accelerate \
Pointer_Button1 Pointer_Button2 Pointer_Button3 Pointer_Button4 Pointer_Button5 \
Pointer_Button_Dflt Pointer_DblClick1 Pointer_DblClick2 Pointer_DblClick3 Pointer_DblClick4 \
Pointer_DblClick5 Pointer_DblClick_Dflt Pointer_DfltBtnNext Pointer_DfltBtnPrev Pointer_Down \
Pointer_DownLeft Pointer_DownRight Pointer_Drag1 Pointer_Drag2 Pointer_Drag3 Pointer_Drag4 \
Pointer_Drag5 Pointer_Drag_Dflt Pointer_EnableKeys Pointer_Left Pointer_Right Pointer_Up \
Pointer_UpLeft Pointer_UpRight Prev_Virtual_Screen Print Prior Q R R1 R10 R11 R12 R13 R14 R15 R2 \
R3 R4 R5 R6 R7 R8 R9 Racute Rcaron Rcedilla Redo RepeatKeys_Enable Return Right RupeeSign S SCHWA \
Sabovedot Sacute Scaron Scedilla Scircumflex Scroll_Lock Select Shift_L Shift_Lock Shift_R \
SlowKeys_Enable StickyKeys_Enable SunAgain SunAltGraph SunCompose SunFind SunPageDown SunPageUp \
SunPrint_Screen SunStop SunUndo Super_L Super_R Sys_Req T THORN Tab Tabovedot Tcaron Tcedilla \
Terminate_Server Thorn Tslash U Uacute Ubelowdot Ubreve Ucircumflex Udiaeresis Udoubleacute \
Ugrave Uhook Uhorn Uhornacute Uhornbelowdot Uhorngrave Uhornhook Uhorntilde Umacron Undo Uogonek \
Up Uring Utilde V VoidSymbol W Wacute Wcircumflex Wdiaeresis Wgrave WonSign X Xabovedot Y Yacute \
Ybelowdot Ycircumflex Ydiaeresis Ygrave Yhook Ytilde Z Zabovedot Zacute Zcaron Zstroke a aacute \
abelowdot abovedot abreve abreveacute abrevebelowdot abrevegrave abrevehook abrevetilde \
acircumflex acircumflexacute acircumflexbelowdot acircumflexgrave acircumflexhook \
acircumflextilde acute adiaeresis ae agrave ahook amacron ampersand aogonek apostrophe approxeq \
approximate aring asciicircum asciitilde asterisk at atilde b babovedot backslash ballotcross bar \
because botintegral botleftparens botleftsqbracket botrightparens botrightsqbracket bott \
braceleft braceright bracketleft bracketright breve brokenbar c c_h cabovedot cacute careof caret \
caron ccaron ccedilla ccircumflex cedilla cent ch checkerboard checkmark circle club colon \
combining_acute combining_belowdot combining_grave combining_hook combining_tilde comma \
containsas copyright cr crossinglines cuberoot currency d dabovedot dagger dcaron dead_A dead_E \
dead_I dead_O dead_SCHWA dead_U dead_a dead_abovecomma dead_abovedot dead_abovereversedcomma \
dead_abovering dead_aboveverticalline dead_acute dead_belowbreve dead_belowcircumflex \
dead_belowcomma dead_belowdiaeresis dead_belowdot dead_belowmacron dead_belowring dead_belowtilde \
dead_belowverticalline dead_breve dead_capital_schwa dead_caron dead_cedilla dead_circumflex \
dead_currency dead_dasia dead_diaeresis dead_doubleacute dead_doublegrave dead_e dead_grave \
dead_greek dead_hamza dead_hook dead_horn dead_i dead_invertedbreve dead_iota \
dead_longsolidusoverlay dead_lowline dead_macron dead_o dead_ogonek dead_perispomeni dead_psili \
dead_schwa dead_semivoiced_sound dead_small_schwa dead_stroke dead_tilde dead_u dead_voiced_sound \
decimalpoint degree diaeresis diamond digitspace dintegral division dollar doubbaselinedot \
doubleacute doubledagger doublelowquotemark downarrow downcaret downshoe downstile downtack \
dstroke e eabovedot eacute ebelowdot ecaron ecircumflex ecircumflexacute ecircumflexbelowdot \
ecircumflexgrave ecircumflexhook ecircumflextilde ediaeresis egrave ehook eightsubscript \
eightsuperior elementof ellipsis em3space em4space emacron emdash emfilledcircle emfilledrect \
emopencircle emopenrectangle emptyset emspace endash enfilledcircbullet enfilledsqbullet eng \
enopencircbullet enopensquarebullet enspace eogonek equal eth etilde exclam exclamdown ezh f \
fabovedot femalesymbol ff figdash filledlefttribullet filledrectbullet filledrighttribullet \
filledtribulletdown filledtribulletup fiveeighths fivesixths fivesubscript fivesuperior \
fourfifths foursubscript foursuperior fourthroot function g gabovedot gbreve gcaron gcedilla \
gcircumflex grave greater greaterthanequal guillemetleft guillemetleft2 guillemetright \
guillemotleft guillemotright h hairspace hcircumflex heart hebrew_doublelowline horizconnector \
horizlinescan1 horizlinescan3 horizlinescan5 horizlinescan7 horizlinescan9 hstroke ht hyphen i \
iacute ibelowdot ibreve icircumflex identical idiaeresis idotless ifonlyif igrave ihook imacron \
implies includedin includes infinity integral intersection iogonek itilde j jcircumflex jot k \
kana_switch kappa kcedilla kra l lacute latincross lbelowdot lcaron lcedilla leftanglebracket \
leftarrow leftcaret leftdoublequotemark leftmiddlecurlybrace leftopentriangle leftpointer \
leftradical leftshoe leftsinglequotemark leftt lefttack less lessthanequal lf logicaland \
logicalor lowleftcorner lowrightcorner lstroke m mabovedot macron malesymbol maltesecross \
masculine minus minutes mu multiply musicalflat musicalsharp n nabla nacute ncaron ncedilla \
ninesubscript ninesuperior nl nobreakspace notapproxeq notelementof notequal notidentical notsign \
ntilde numbersign numerosign o oacute obarred obelowdot ocaron ocircumflex ocircumflexacute \
ocircumflexbelowdot ocircumflexgrave ocircumflexhook ocircumflextilde odiaeresis odoubleacute oe \
ogonek ograve ohook ohorn ohornacute ohornbelowdot ohorngrave ohornhook ohorntilde omacron \
oneeighth onefifth onehalf onequarter onesixth onesubscript onesuperior onethird ooblique \
openrectbullet openstar opentribulletdown opentribulletup ordfeminine ordmasculine oslash otilde \
overbar overline p pabovedot paragraph parenleft parenright partdifferential partialderivative \
percent period periodcentered permille phonographcopyright plus plusminus prescription punctspace \
q quad question questiondown quotedbl quoteleft quoteright r racute radical rcaron rcedilla \
registered rightanglebracket rightarrow rightcaret rightdoublequotemark rightmiddlecurlybrace \
rightopentriangle rightpointer rightshoe rightsinglequotemark rightt righttack s sabovedot sacute \
scaron scedilla schwa scircumflex script_switch seconds section semicolon seveneighths \
sevensubscript sevensuperior signaturemark signifblank similarequal singlelowquotemark \
sixsubscript sixsuperior slash soliddiamond space squareroot ssharp sterling stricteq t tabovedot \
tcaron tcedilla telephone telephonerecorder therefore thinspace thorn threeeighths threefifths \
threequarters threesubscript threesuperior tintegral topintegral topleftparens topleftradical \
topleftsqbracket toprightparens toprightsqbracket topt trademark tslash twofifths twosubscript \
twosuperior twothirds u uacute ubelowdot ubreve ucircumflex udiaeresis udoubleacute ugrave uhook \
uhorn uhornacute uhornbelowdot uhorngrave uhornhook uhorntilde umacron underbar underscore union \
uogonek uparrow upcaret upleftcorner uprightcorner upshoe upstile uptack uring utilde v variation \
vertbar vertconnector vt w wacute wcircumflex wdiaeresis wgrave x xabovedot y yacute ybelowdot \
ycircumflex ydiaeresis yen ygrave yhook ytilde z zabovedot zacute zcaron zerosubscript \
zerosuperior zstroke "
