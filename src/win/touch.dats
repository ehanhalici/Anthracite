#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/touch.sats"

implement touch_rules() = @{slop = 8, hold = 400}

implement touch_rules_of(slop, hold) = let
    val own = touch_rules()
in
    @{
        slop = (
            if slop < 1 then
                own.slop
            else if slop > 1024 then
                own.slop
            else
                slop
        ),
        hold = (
            if hold < 1 then
                own.hold
            else if hold > 60000 then
                own.hold
            else
                hold
        )
    }
end

(* ---- Places and times ---- *)

fn px_held(v: [n:int | ~4 * PX_MAX <= n; n <= 4 * PX_MAX] int(n)):<> Px =
    if v > PX_MAX_VALUE then
        PX_MAX_VALUE
    else if v < ~PX_MAX_VALUE then
        ~PX_MAX_VALUE
    else
        v

fn time_between(from: TouchTime, to: TouchTime):<> TouchTime = if to > from then to - from else 0

(* Past this both ways a distance is one, whatever it is. *)
#define FAR 4096

fn far_held(
    v: [n:int | ~16 * PX_MAX <= n; n <= 16 * PX_MAX] int(n)
):<> [n:int | ~FAR <= n; n <= FAR] int(n) =
    if v > FAR then
        FAR
    else if v < ~FAR then
        ~FAR
    else
        v

fn square{v:int | ~FAR <= v; v <= FAR}(v: int(v)):<> [q:nat | q <= 16777216] int(q) = let
    val a = (if v < 0 then ~v else v): [a:nat | a <= FAR] int(a)
    val (pf | q) = arith_mul_bounded{FAR,FAR}(a, a)
    prval () = arith_mul_nat_bound{FAR,FAR}(pf)
in
    q
end

fn has_moved(s: TouchState, rules: TouchRules, x: Px, y: Px):<> bool = let
    val dx = square(far_held(x - s.down_x))
    val dy = square(far_held(y - s.down_y))
in
    dx + dy > square(rules.slop)
end

(* ---- Speed ---- *)

(* The older of the two places is this long ago, or twice that. *)
#define MARK_MS 40
(* A finger that lies this long before it leaves throws nothing; one that left from another place did not lie. *)
#define STILL_MS 60

fn marked(s: &TouchState >> _, at: TouchTime, y: Px):<!wrt> void =
    if time_between(s.new.at, at) < MARK_MS then
        ()
    else let
        val () = s.old := s.new
    in
        s.new := @{at = at, y = y}
    end

fn speed_held(v: [n:int | ~268435456 <= n; n <= 268435456] int(n)):<> TouchSpeed =
    if v > 768000 then
        768000
    else if v < ~768000 then
        ~768000
    else
        v

(* A signed quotient by a positive divisor, toward 0. *)
fn over{n:int | ~268435456 <= n; n <= 268435456}{d:pos}(
    n: int(n),
    d: int(d)
):<> [q:int | ~268435456 <= q; q <= 268435456] int(q) = let
    val a = (if n < 0 then ~n else n): [a:nat | a <= 268435456] int(a)
    val q = arith_ndiv(a, d)
    val q = (
        if q < 0 then
            0
        else if q > 268435456 then
            268435456
        else
            q
    ): [q:nat | q <= 268435456] int(q)
in
    if n < 0 then ~q else q
end

fn speed_of(s: TouchState, at: TouchTime, y: Px):<> TouchSpeed = let
    val ago = time_between(s.old.at, at)
in
    if y = s.y andalso time_between(s.at, at) > STILL_MS then
        0
    else if ago <= 0 then
        0
    else
        speed_held(over(64000 * far_held(y - s.old.y), ago))
end

(* ---- The glide ---- *)

(* A glide slows down to an e-th in this time. *)
#define SLOWING_MS 325
(* Slower than 120 pixels a second a glide does not start, and slower than 24 it ends. *)
#define THROWN 7680
#define SLOWEST 1536
(* The longest step of a glide: a frame that took longer does not throw the page. *)
#define STEP_MS 100

fn is_slower(v: TouchSpeed, than: [n:nat | n <= 768000] int(n)):<> bool = v < than andalso v > ~than

fn step_of(s: TouchState, at: TouchTime):<> [n:nat | n <= STEP_MS] int(n) = let
    val dt = time_between(s.at, at)
in
    if dt > STEP_MS then STEP_MS else dt
end

(* speed over a step, whose product is at most 768000 * 325 *)
fn product{B:nat | B <= 325}{v,n:int | ~768000 <= v; v <= 768000; 0 <= n; n <= B}(
    v: int(v),
    n: int(n),
    bound: int(B)
):<> [p:int | ~249600000 <= p; p <= 249600000] int(p) = let
    val (pf | p) = arith_mul_bounded{768000,325}(v, n)
    prval () = arith_mul_bound_lemma{768000,325}(pf)
in
    p
end

(* ---- What comes of a touch ---- *)

fn gesture(kind: GestureKind, x: Px, y: Px):<> Gesture = @{kind = kind, x = x, y = y}

fn nothing():<> Gesture = gesture(GestureNone(), 0, 0)

fn placed(s: &TouchState >> _, touch: Touch):<!wrt> void = let
    val () = s.at := touch.at
    val () = s.x := touch.x
in
    s.y := touch.y
end

fn pressed(s: &TouchState >> _, touch: Touch):<!wrt> void = let
    (* a finger that stops a glide only stops it *)
    val stops = (
        case+ s.phase of
        | PhaseGliding() => true
        | PhaseRest() => false
        | PhasePressed() => false
        | PhaseCaught() => false
        | PhaseSpent() => false
        | PhasePulling() => false
        | PhaseTwo() => false
    ): bool
    val () = placed(s, touch)
    val phase = (if stops then PhaseCaught() else PhasePressed()): TouchPhase
    val () = s.phase := phase
    val () = s.down_at := touch.at
    val () = s.down_x := touch.x
    val () = s.down_y := touch.y
    val () = s.old := @{at = touch.at, y = touch.y}
in
    s.new := s.old
end

(* A finger that lay until now moves on, once it is further than the slop. *)
fn pull_begun(s: &TouchState >> _, rules: TouchRules, touch: Touch):<!wrt> Gesture = let
    val () = marked(s, touch.at, touch.y)
    val () = placed(s, touch)
in
    if has_moved(s, rules, touch.x, touch.y) then let
        val () = s.phase := PhasePulling()
    in
        gesture(GesturePull(), s.down_x, s.down_y)
    end else
        nothing()
end

fn moved(s: &TouchState >> _, rules: TouchRules, touch: Touch):<!wrt> Gesture =
    case+ s.phase of
    | PhasePulling() => let
            val () = marked(s, touch.at, touch.y)
            val () = placed(s, touch)
        in
            gesture(GesturePulled(), touch.x, touch.y)
        end
    | PhasePressed() => pull_begun(s, rules, touch)
    | PhaseCaught() => pull_begun(s, rules, touch)
    | PhaseSpent() => nothing()
    | PhaseRest() => nothing()
    | PhaseGliding() => nothing()
    | PhaseTwo() => nothing()

fn left(s: &TouchState >> _, touch: Touch):<!wrt> Gesture =
    case+ s.phase of
    | PhasePressed() => let
            val () = s.phase := PhaseRest()
        in
            gesture(GestureTap(), s.down_x, s.down_y)
        end
    | PhasePulling() => let
            val speed = speed_of(s, touch.at, touch.y)
            val () = placed(s, touch)
        in
            if is_slower(speed, THROWN) then let
                val () = s.phase := PhaseRest()
            in
                gesture(GestureLeft(), touch.x, touch.y)
            end else let
                val () = s.phase := PhaseGliding()
                val () = s.speed := speed
                val () = s.rest := 0
            in
                gesture(GesturePulled(), touch.x, touch.y)
            end
        end
    | PhaseRest() => nothing()
    | PhaseGliding() => nothing()
    | PhaseSpent() => let
            val () = s.phase := PhaseRest()
        in
            nothing()
        end
    | PhaseCaught() => let
            val () = s.phase := PhaseRest()
        in
            nothing()
        end
    | PhaseTwo() => let
            val () = s.phase := PhaseRest()
        in
            nothing()
        end

fn lost(s: &TouchState >> _):<!wrt> Gesture = let
    val was = s.phase
    val () = s.phase := PhaseRest()
in
    case+ was of
    | PhasePulling() => gesture(GestureLeft(), s.x, s.y)
    | PhaseGliding() => gesture(GestureLeft(), s.x, s.y)
    | PhaseRest() => nothing()
    | PhasePressed() => nothing()
    | PhaseCaught() => nothing()
    | PhaseSpent() => nothing()
    | PhaseTwo() => nothing()
end

(* The fingers are an eighth further apart than at the last step, or as much closer. *)
fn spread(s: &TouchState >> _, apart: Px):<!wrt> Gesture = let
    val was = s.down_x
in
    if apart < 1 then
        nothing()
    else if 8 * apart >= 9 * was then let
        val () = s.down_x := apart
    in
        gesture(GestureWider(), s.x, s.y)
    end else if 9 * apart <= 8 * was then let
        val () = s.down_x := apart
    in
        gesture(GestureCloser(), s.x, s.y)
    end else
        nothing()
end

(* From here on down_x is how far they are apart, and x, y the place where the first one was. *)
fn two_begun(s: &TouchState >> _, touch: Touch):<!wrt> void = let
    val () = s.phase := PhaseTwo()
in
    s.down_x := (if touch.x > 0 then touch.x else 1)
end

(* The pull that went on, or its glide, is over. *)
fn two_ends_pull(s: &TouchState >> _, touch: Touch):<!wrt> Gesture = let
    val () = two_begun(s, touch)
in
    gesture(GestureLeft(), s.x, s.y)
end

fn two_of_none(s: &TouchState >> _, touch: Touch):<!wrt> Gesture = let
    val () = two_begun(s, touch)
in
    nothing()
end

fn two(s: &TouchState >> _, touch: Touch):<!wrt> Gesture =
    case+ s.phase of
    | PhaseTwo() => spread(s, touch.x)
    | PhasePulling() => two_ends_pull(s, touch)
    | PhaseGliding() => two_ends_pull(s, touch)
    | PhaseRest() => two_of_none(s, touch)
    | PhasePressed() => two_of_none(s, touch)
    | PhaseSpent() => two_of_none(s, touch)
    | PhaseCaught() => two_of_none(s, touch)

fn held(s: &TouchState >> _, rules: TouchRules, at: TouchTime):<!wrt> Gesture =
    if time_between(s.down_at, at) < rules.hold then
        nothing()
    else let
        val () = s.phase := PhaseSpent()
    in
        gesture(GestureHold(), s.down_x, s.down_y)
    end

fn glided(s: &TouchState >> _, at: TouchTime):<!wrt> Gesture = let
    val dt = step_of(s, at)
    val way = product{100}(s.speed, dt, 100) + s.rest
    val whole = far_held(over(way, 64000))
    val left = way - 64000 * whole
    val rest = (
        if left <= ~64000 then
            0
        else if left >= 64000 then
            0
        else
            left
    ): [r:int | ~64000 < r; r < 64000] int(r)
    val slowed = speed_held(over(product{325}(s.speed, SLOWING_MS - dt, 325), SLOWING_MS))
    val () = s.at := at
    val () = s.rest := rest
    val () = s.speed := slowed
in
    if is_slower(slowed, SLOWEST) then let
        val () = s.phase := PhaseRest()
    in
        gesture(GestureLeft(), s.x, s.y)
    end else if whole = 0 then
        nothing()
    else let
        val () = s.y := px_held(s.y + whole)
    in
        gesture(GesturePulled(), s.x, s.y)
    end
end

fn ticked(s: &TouchState >> _, rules: TouchRules, at: TouchTime):<!wrt> Gesture =
    case+ s.phase of
    | PhasePressed() => held(s, rules, at)
    | PhaseCaught() => nothing()
    | PhaseGliding() => glided(s, at)
    | PhaseRest() => nothing()
    | PhaseSpent() => nothing()
    | PhasePulling() => nothing()
    | PhaseTwo() => nothing()

implement touch_rest() = let
    val mark = @{at = 0, y = 0}: TouchMark
in
    @{
        phase = PhaseRest(),
        at = 0,
        x = 0,
        y = 0,
        down_at = 0,
        down_x = 0,
        down_y = 0,
        old = mark,
        new = mark,
        speed = 0,
        rest = 0
    }
end

implement touch_taken(state, rules, touch) =
    case+ touch.kind of
    | TouchDown() => let
            val () = pressed(state, touch)
        in
            nothing()
        end
    | TouchMove() => moved(state, rules, touch)
    | TouchUp() => left(state, touch)
    | TouchTwo() => two(state, touch)
    | TouchLost() => lost(state)
    | TouchTick() => ticked(state, rules, touch.at)

(* A frame waits for the screen by itself: a glide only must not run without a pause where nothing is drawn. *)
#define GLIDE_WAIT 2

implement touch_due(state, rules, now) =
    case+ state.phase of
    | PhasePressed() => let
            val hold = rules.hold
            val lain = time_between(state.down_at, now)
        in
            if lain >= hold then 0 else hold - lain
        end
    | PhaseGliding() => GLIDE_WAIT
    | PhaseRest() => ~1
    | PhaseSpent() => ~1
    | PhaseCaught() => ~1
    | PhasePulling() => ~1
    | PhaseTwo() => ~1
