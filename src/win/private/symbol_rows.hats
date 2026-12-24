(* Made by tests/win/keyboard_oracle.py, which says what is kept and from where: not written by
   hand. Six bits a character, read by table_rows.hats. *)
stadef CHAR_ROWS = 378

macdef CHAR_ROW_COUNT = 378

stadef LOWER_RUNS = 211

macdef LOWER_RUN_COUNT = 211

stadef UPPER_RUNS = 114

macdef UPPER_RUN_COUNT = 114

(* The symbols that are not their character's number. *)
fn char_keys():<> string(5 * CHAR_ROWS) = "aF@@@bF@@@cF@@@eF@@@fF@@@iF@@@jF@@@kF@@@lF@@@nF@@@oF@@@qF@@@rF@@@sF@@@uF@@@vF@@@wF@@@yF@@@\
zF@@@{F@@@|F@@@}F@@@~F@@@?F@@@@G@@@CG@@@EG@@@FG@@@HG@@@JG@@@LG@@@OG@@@PG@@@QG@@@RG@@@UG@@@XG@@@\
YG@@@[G@@@^G@@@`G@@@cG@@@eG@@@fG@@@hG@@@jG@@@lG@@@oG@@@pG@@@qG@@@rG@@@uG@@@xG@@@yG@@@{G@@@~G@@@\
?G@@@aJ@@@fJ@@@iJ@@@kJ@@@lJ@@@qJ@@@vJ@@@yJ@@@{J@@@|J@@@EK@@@FK@@@UK@@@XK@@@]K@@@^K@@@eK@@@fK@@@\
uK@@@xK@@@}K@@@~K@@@bN@@@cN@@@eN@@@fN@@@jN@@@kN@@@lN@@@sN@@@uN@@@vN@@@zN@@@{N@@@|N@@@}N@@@?N@@@\
@O@@@GO@@@LO@@@OO@@@QO@@@RO@@@SO@@@YO@@@]O@@@^O@@@`O@@@gO@@@lO@@@oO@@@qO@@@rO@@@sO@@@yO@@@}O@@@\
~O@@@~Q@@@lV@@@{V@@@?V@@@AW@@@BW@@@CW@@@DW@@@EW@@@FW@@@GW@@@HW@@@IW@@@JW@@@KW@@@LW@@@MW@@@NW@@@\
OW@@@PW@@@QW@@@RW@@@SW@@@TW@@@UW@@@VW@@@WW@@@XW@@@YW@@@ZW@@@`W@@@aW@@@bW@@@cW@@@dW@@@eW@@@fW@@@\
gW@@@hW@@@iW@@@jW@@@kW@@@lW@@@mW@@@nW@@@oW@@@pW@@@qW@@@rW@@@pZ@@@o^@@@D_@@@H_@@@L_@@@P_@@@R_@@@\
V_@@@W_@@@Y_@@@d_@@@h_@@@l_@@@p_@@@r_@@@v_@@@w_@@@y_@@@ab@@@bb@@@cb@@@db@@@eb@@@fb@@@gb@@@hb@@@\
ib@@@jb@@@kb@@@lb@@@mb@@@nb@@@ob@@@pb@@@|b@@@}b@@@~b@@@?b@@@@c@@@Ac@@@Bc@@@Ec@@@Hc@@@Ic@@@Mc@@@\
Nc@@@Oc@@@Vc@@@Zc@@@[c@@@\\c@@@]c@@@^c@@@_c@@@oc@@@vc@@@{c@@@|c@@@}c@@@~c@@@`g@@@ag@@@bg@@@cg@@@\
dg@@@eg@@@hg@@@ig@@@jg@@@kg@@@lg@@@mg@@@ng@@@og@@@pg@@@qg@@@rg@@@sg@@@tg@@@ug@@@vg@@@wg@@@xg@@@\
aj@@@bj@@@cj@@@dj@@@ej@@@fj@@@gj@@@hj@@@ij@@@jj@@@lj@@@nj@@@oj@@@pj@@@qj@@@rj@@@sj@@@tj@@@uj@@@\
vj@@@wj@@@xj@@@{j@@@|j@@@}j@@@~j@@@Ck@@@Dk@@@Ek@@@Fk@@@Ik@@@Jk@@@Lk@@@Mk@@@Nk@@@Ok@@@Pk@@@Qk@@@\
Rk@@@Sk@@@Tk@@@Uk@@@Vk@@@Wk@@@Yk@@@[k@@@\\k@@@]k@@@^k@@@_k@@@`k@@@ak@@@bk@@@ck@@@dk@@@ek@@@fk@@@\
gk@@@hk@@@ik@@@jk@@@kk@@@lk@@@mk@@@nk@@@pk@@@qk@@@rk@@@sk@@@tk@@@uk@@@vk@@@wk@@@xk@@@yk@@@zk@@@\
{k@@@|k@@@}k@@@~k@@@cn@@@fn@@@hn@@@in@@@@o@@@Bo@@@Co@@@Do@@@Fo@@@Jo@@@Lo@@@No@@@Oo@@@So@@@Vo@@@\
Xo@@@Zo@@@\\o@@@|o@@@_s@@@?{@@@|NA@@}NA@@~NA@@lBB@@H|O@@I|O@@J|O@@K|O@@M|O@@[|O@@@~O@@I~O@@M~O@@\
j~O@@k~O@@l~O@@m~O@@n~O@@o~O@@p~O@@q~O@@r~O@@s~O@@t~O@@u~O@@v~O@@w~O@@x~O@@y~O@@}~O@@??O@@"

(* The character of each. *)
fn char_values():<> string(3 * CHAR_ROWS) = "DD@XK@AE@}D@ZE@`E@^E@dE@yE@}E@{E@ED@[K@BE@~D@[E@GK@aE@_E@eE@zE@]K@~E@|E@TE@BD@yD@FD@LD@XD@ZD@\
ND@PD@CE@GE@PE@XE@nE@pE@bE@UE@CD@zD@GD@MD@YD@[D@OD@QD@DE@HE@QE@YE@oE@qE@cE@YK@fD@dD@pD@^D@tD@gD@\
eD@qD@_D@uD@JD@HD@`D@\\D@lE@\\E@KD@ID@aD@]D@mE@]E@xD@VE@hD@{D@RD@bD@fE@WE@iD@|D@SD@cD@gE@JE@KE@@D@\
nD@VD@jD@EE@LE@vD@rE@hE@jE@AD@oD@WD@kD@FE@ME@wD@sE@iE@kE@~@BLX@[X@_X@aX@bX@cX@dX@eX@fX@gX@hX@iX@\
jX@kX@lX@mX@nX@oX@pX@qX@rX@sX@tX@uX@vX@wX@xX@yX@zX@@Y@AY@BY@CY@DY@EY@FY@GY@HY@IY@JY@KY@LY@MY@NY@\
OY@PY@QY@RY@VDBU@BTN@XN@\\N@`N@cN@fN@gN@iN@tN@xN@|N@@O@CO@FO@GO@IO@wNBLTB@TB`LBaLBBTBaNBcNBdNBfNB\
[NB]NB^NB`NBhNBlNBdIB`IBeIBkHBtHB]HB^HBGHB|HBCIBTGBRGBaIBZHBBJBCJBiHBjHBgHBhHBBHBRF@PFBQFBRFBSFB\
FWBRVBIPBLPBMPBJPBdPBKPBXTBPTBLTBTTB|TBzNB{NB@TB|NB}NB\\TBdTBtTBlTBBTBC@BB@BD@BE@BG@BH@BI@BJ@BT@B\
S@BcPBf@Be@BSEBTEBUEBVEBWEBXEBYEBZEBEDBR@Bh_Bn@@i_B[EB\\EB]EB^EBbDBSXBAWBwVBKWBoVBX@BY@B\\@B]@B^DB\
p@Br@Bs@B]\\BlVB@WBvVBOWBnVBfWBkVBmVBsVB}VBFXBb@BjVBrVB|VB\\XB^XBcYBfYBeYB`\\B`@Ba@BS\\BW\\BoYBmYB\
BYB@YBNXBULBWDBx@BZ@B^@B|@@~@@hHBgHBoB@dJBiHBJLB_A@XHBUNBeJBKWBHLBjHBCJBBJBcJBbJBW@BiBBRE@SE@xE@\
lBBH@@I@@J@@K@@M@@[@@`@@I@@M@@j@@k@@l@@m@@n@@o@@p@@q@@r@@s@@t@@u@@v@@w@@x@@y@@}@@?A@"

(* The first symbol of each run of lower-case letters. *)
fn lower_keys():<> string(5 * LOWER_RUNS) = "aA@@@jB@@@uB@@@zB@@@_C@@@`C@@@xC@@@?C@@@qF@@@vF@@@yF@@@~F@@@`G@@@cG@@@fG@@@oG@@@uG@@@xG@@@\
{G@@@~G@@@qJ@@@vJ@@@yJ@@@{J@@@eK@@@uK@@@xK@@@}K@@@bN@@@sN@@@vN@@@zN@@@?N@@@`O@@@gO@@@lO@@@oO@@@\
rO@@@yO@@@}O@@@d_@@@h_@@@l_@@@p_@@@v_@@@y_@@@vc@@@}NA@@AD@@AqD@@AsD@@AxD@@AzD@@AIE@@AKE@@AzE@@A\
?E@@A@F@@ACF@@AHF@@ALF@@AMF@@ARF@@AUF@@AYF@@AZF@@A[F@@A^F@@AaF@@AhF@@AjF@@AmF@@ApF@@AtF@@AyF@@A\
zF@@A}F@@A~F@@A?F@@AFG@@AIG@@ALG@@ANG@@A]G@@A_G@@ApG@@AsG@@AuG@@AyG@@AaH@@AcH@@AtH@@A|H@@A?H@@A\
BI@@AGI@@API@@AQI@@ARI@@ASI@@ATI@@AUI@@AVI@@AXI@@AYI@@AZI@@A[I@@A\\I@@A]I@@A`I@@AaI@@AbI@@AcI@@A\
dI@@AeI@@AfI@@AgI@@AhI@@AiI@@AjI@@AkI@@AlI@@AmI@@AoI@@ApI@@AqI@@ArI@@AsI@@AuI@@AvI@@A}I@@A~I@@A\
@J@@AAJ@@ABJ@@ACJ@@ADJ@@AGJ@@AHJ@@AIJ@@AJJ@@ALJ@@AMJ@@ARJ@@ASJ@@AVJ@@A]J@@A^J@@A_J@@A@K@@A`K@@A\
EM@@ArN@@AxN@@A@tA@AyuA@AzuA@A}uA@A~uA@ANvA@AOvA@AAxA@AVzA@A[zA@A\\zA@A_zA@AazA@AqAB@A?AB@APBB@A\
JDB@ANDB@ASDB@AoDB@AtDB@AyDB@A|DB@AFEB@ANEB@ApEB@ADFB@APSB@AaqB@AeqB@AfqB@AhqB@AqqB@AsqB@AtqB@A\
vqB@AwqB@Ac\\J@Ap\\J@As\\J@Ap]J@Az]J@A?]J@AL^J@AN^J@AQ^J@AT^J@AU^J@AW^J@Ao^J@Au^J@AH_J@AM_J@Aq_J@A\
v_J@Ax_J@A@lO@A"

(* How far the last is from it, how far one is from the next, and the capital of the first
   (itself when it has none). *)
fn lower_values():<> string(8 * LOWER_RUNS) = "Y@AAA@@@@@AjB@@@@@AL_@@@@@AzB@@@@@A^zA@AV@A@C@@@F@AXC@@@@@A~NA@@D@BaF@@@@@AfF@@@C@AiF@@@\
A@AnF@@@@@A@G@@@B@BCG@@@F@BFG@@@C@AOG@@@@@AUG@@@A@AXG@@@@@A[G@@@@@A^G@@@@@AaJ@@@@@AfJ@@@@@AIA@@@\
A@AkJ@@@A@AEK@@@@@AUK@@@@@AXK@@@A@A]K@@@@@AbN@@@B@BcN@@@@@AfN@@@B@AjN@@@@@A}N@@@@@A@O@@@@@AGO@@@\
@@ALO@@@B@BOO@@@A@ARO@@@@@AYO@@@A@A]O@@@@@AD_@@@@@AH_@@@@@AL_@@@B@BP_@@@A@AV_@@@@@AY_@@@@@AQF@@A\
@@A|NA@@n@B@D@@A@@AIA@@@D@BrD@@A@@AxD@@AN@ByD@@A@@AIE@@Al@BJE@@AD@ByE@@A@@ASA@@@@@ACI@@AB@BBF@@A\
@@AGF@@A@@AKF@@A@@AMF@@A@@AQF@@A@@AvG@@A@@AXF@@A@@A}H@@A@@A\\_J@A@@A`H@@AD@B`F@@A@@AgF@@AA@AjF@@A\
@@AlF@@A@@AoF@@AB@BsF@@A@@AxF@@A@@AzF@@A@@A|F@@A@@A~F@@A@@AwG@@A@@ADG@@A@@AGG@@A@@AJG@@AN@BMG@@A\
@@ANF@@AP@B^G@@A@@ApG@@A@@AqG@@A@@AtG@@Af@BxG@@A@@AaH@@AP@BbH@@AE@AtH@@A@@A{H@@AA@A~qB@A@@AAI@@A\
H@BFI@@A@@AoqB@A@@AmqB@A@@ApqB@A@@AAF@@A@@AFF@@A@@AUI@@AA@AIF@@A@@AXI@@A@@AOF@@A@@AZI@@A@@APF@@A\
@@Ak^J@AB@A]I@@A@@ASF@@A@@Al^J@A@@AbI@@A@@ATF@@A@@AK_J@A@@AM^J@A@@Aj^J@A@@AgI@@A@@AWF@@A@@AVF@@A\
@@An^J@A@@AbqB@A@@Am^J@AA@AmI@@A@@A\\F@@A@@ApI@@A@@AnqB@A@@A]F@@AA@AsI@@A@@A_F@@AF@AvI@@A@@AdqB@A\
A@A~I@@A@@AfF@@A@@AAJ@@A@@AE_J@A@@AiF@@AB@ADJ@@A@@Aq^J@A@@AnF@@A@@ADI@@AA@AqF@@A@@AEI@@AD@AMJ@@A\
@@AwF@@A@@ASJ@@AF@AVJ@@A@@Ar^J@A@@Ap^J@AY@A_J@@AA@A@K@@AD@A`K@@A@@AYN@@AA@ARN@@A@@AXN@@AxAA@tA@A\
@@A}]J@AB@AzuA@A@@AcqB@AO@A~uA@A@@AF_J@Ap@AOvA@ATBB@xA@AD@AVzA@A@@A`yA@AA@A\\zA@A@@A_zA@A^AB`zA@A\
@@AqAB@A@@A?AB@AL@APBB@A@@AJDB@AA@ANDB@A@@ASDB@A@@AoDB@A@@AtDB@A@@AyDB@AA@A|DB@AC@AFEB@A@@ArDB@A\
O@A`EB@A@@ACFB@AY@AvRB@A@@A`qB@A@@AzH@@A@@A~H@@AD@BgqB@A@@AqqB@A@@ArqB@A@@AtqB@A@@AuqB@AF@AwqB@A\
L@Bb\\J@AA@Ap\\J@A|@Br\\J@AH@Ap]J@AB@By]J@AH@B~]J@A@@AK^J@A@@AN^J@AB@BP^J@A@@AD_J@A@@AU^J@A\
R@BV^J@A@@Ao^J@AN@Bt^J@AB@BG_J@AN@BL_J@AC@Aq_J@A@@Au_J@AB@Ax_J@AF@A@lO@A"

(* The first symbol of each run of upper-case and title-case letters. *)
fn upper_keys():<> string(5 * UPPER_RUNS) = "AA@@@@C@@@XC@@@aF@@@fF@@@iF@@@nF@@@@G@@@CG@@@FG@@@OG@@@UG@@@XG@@@[G@@@^G@@@aJ@@@fJ@@@iJ@@@\
lJ@@@EK@@@UK@@@XK@@@]K@@@cN@@@fN@@@jN@@@}N@@@@O@@@GO@@@LO@@@OO@@@RO@@@YO@@@]O@@@D_@@@H_@@@L_@@@\
P_@@@V_@@@Y_@@@|NA@@@D@@AyD@@AJE@@AyE@@AAF@@ADF@@AGF@@AJF@@ANF@@ASF@@AVF@@A\\F@@A_F@@AbF@@AgF@@A\
lF@@AoF@@ArF@@AuF@@AxF@@A|F@@ADG@@AGG@@AJG@@AMG@@A^G@@AqG@@AtG@@AwG@@AzG@@AzH@@A}H@@AAI@@ADI@@A\
HI@@AcN@@A@xA@A^zA@ABDB@AGDB@AKDB@APDB@AUDB@AYDB@AdDB@AkDB@ApDB@A~DB@AEEB@A`EB@ACFB@AvRB@A`qB@A\
cqB@AgqB@AnqB@ArqB@AuqB@A~qB@Ab\\J@Ar\\J@Ay]J@A~]J@AK^J@AP^J@AV^J@Ak^J@Ap^J@Av^J@AE_J@AI_J@AL_J@A\
u_J@A"

(* How far the last is from it, and how far one is from the next. *)
fn upper_values():<> string(3 * UPPER_RUNS) = "Y@AV@AF@AD@B@@AC@AA@A@@AB@BF@BC@A@@AA@A@@A@@A@@A@@AB@B@@AA@A@@A@@AA@AB@B@@AB@A@@A@@A@@A@@AB@B\
A@A@@AA@A@@A@@A@@AB@BA@A@@AB@Bv@BN@Bn@BD@BA@AB@BB@BA@AC@AA@AB@AA@AA@AD@BB@BB@BB@BA@AB@B@@A@@AA@A\
A@AA@AN@BP@BA@AB@BA@Ax@BA@AA@AB@BB@AF@B@@ATBB`AB@@A@@AB@AB@A@@AD@AF@BB@AC@AA@A@@AO@A@@AY@AB@BA@A\
F@BB@A@@A@@AA@AL@B|@BD@BH@BB@BB@BT@BC@AD@AN@BB@AB@BP@B@@A"
