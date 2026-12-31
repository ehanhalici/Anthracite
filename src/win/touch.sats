(* What a finger on the screen means. Pure: the window backend hands every touch in with its time, asks how long it may
   wait, and gives the time when that is over; the gestures come out as events of the window. *)
staload "foundation/pixel.sats"

(* A clock in milliseconds that may start again from 0: only the time between two readings counts, and one that goes
   back is none. *)
typedef TouchTime = [t:nat | t <= 2147483647] int(t)

datatype TouchKind =
    | TouchDown
    | TouchMove
    | TouchUp
    (* two fingers are down: x is how far they are apart *)
    | TouchTwo
    (* the system takes the touch for itself *)
    | TouchLost
    (* nothing but the time *)
    | TouchTick

typedef Touch = @{
    kind = TouchKind,
    at = TouchTime,
    x = Px,
    y = Px
}

(* How the system wants it: a finger that moved no more than slop pixels has not moved, and one that lies for hold
   milliseconds holds. *)
typedef TouchRules = @{
    slop = [s:pos | s <= 1024] int(s),
    hold = [h:pos | h <= 60000] int(h)
}

fun touch_rules():<> TouchRules
(* The rules of any two numbers: one that is none of the kind leaves its own. *)
fun touch_rules_of{s,h:int}(slop: int(s), hold: int(h)):<> TouchRules

datatype GestureKind =
    | GestureNone
    (* a short touch at x, y *)
    | GestureTap
    (* the finger lies still at x, y *)
    | GestureHold
    (* the finger that came down at x, y moves on from there *)
    | GesturePull
    (* it is at x, y now; or the page still glides, and this is where the finger would be *)
    | GesturePulled
    (* it left the screen, or the glide is over *)
    | GestureLeft
    (* two fingers went apart, or together, by a step *)
    | GestureWider
    | GestureCloser

typedef Gesture = @{
    kind = GestureKind,
    x = Px,
    y = Px
}

datatype TouchPhase =
    | PhaseRest
    | PhasePressed
    (* the finger stopped a glide: it means nothing until it moves *)
    | PhaseCaught
    (* held, or over in another way: what the finger does until it leaves means nothing *)
    | PhaseSpent
    | PhasePulling
    | PhaseGliding
    | PhaseTwo

(* A place on the way of the finger, for how fast it is. *)
typedef TouchMark = @{
    at = TouchTime,
    y = Px
}

(* 64ths of a pixel in a second, down positive: fine enough that a glide goes as far whatever its steps are. *)
stadef TOUCH_SPEED_MAX = 768000
typedef TouchSpeed = [v:int | ~TOUCH_SPEED_MAX <= v; v <= TOUCH_SPEED_MAX] int(v)

typedef TouchState = @{
    phase = TouchPhase,
    (* the last touch *)
    at = TouchTime,
    x = Px,
    y = Px,
    (* where the finger came down, or how far apart two were at the last step *)
    down_at = TouchTime,
    down_x = Px,
    down_y = Px,
    (* two places behind: the older one is at least a mark's time ago once the finger moves for that long *)
    old = TouchMark,
    new = TouchMark,
    speed = TouchSpeed,
    (* what of a pixel the glide has gone, in 64000ths *)
    rest = [r:int | ~64000 < r; r < 64000] int(r)
}

fun touch_rest():<> TouchState
(* The touch is taken into the state; at most one gesture comes of it. *)
fun touch_taken(state: &TouchState >> _, rules: TouchRules, touch: Touch):<!wrt> Gesture
(* How long after now a tick is due, in milliseconds; ~1 when none is. *)
fun touch_due(
    state: TouchState,
    rules: TouchRules,
    now: TouchTime
):<> [m:int | m >= ~1; m <= 60000] int(m)
