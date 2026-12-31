(* What a finger means (win/touch.sats): each gesture from the touches it is made of, the glide against its own clock, and
   numbers no screen gives. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/touch.sats"
#include "foundation/checked_ix.hats"

fn check(what: string, ok: bool): [x:nat | x <= 1] int(x) = let
    val () =
        if ok then
            ()
        else
            println!("event=check status=failed what=", what)
in
    test_miss(ok)
end

fn code(kind: GestureKind): int =
    case+ kind of
    | GestureNone() => 0
    | GestureTap() => 1
    | GestureHold() => 2
    | GesturePull() => 3
    | GesturePulled() => 4
    | GestureLeft() => 5
    | GestureWider() => 6
    | GestureCloser() => 7

fn feed(s: &TouchState >> _, kind: TouchKind, at: TouchTime, x: Px, y: Px): Gesture =
    touch_taken(s, touch_rules(), @{kind = kind, at = at, x = x, y = y})

fn is(g: Gesture, kind: int, x: Px, y: Px): bool =
    code(g.kind) = kind andalso g.x = x andalso g.y = y

fn none(g: Gesture): bool = code(g.kind) = 0

fn taps(): Nat = let
    var s: TouchState = touch_rest()
    val a = none(feed(s, TouchDown(), 100, 50, 60))
    val b = none(feed(s, TouchMove(), 120, 53, 64))
    val due = touch_due(s, touch_rules(), 120)
    val c = is(feed(s, TouchUp(), 150, 53, 64), 1, 50, 60)
    val after = touch_due(s, touch_rules(), 150)
in
    check("a tap", a andalso b andalso c)
        + check("a finger that lies is waited for", due = 380 andalso after = ~1)
end

fn holds(): Nat = let
    var s: TouchState = touch_rest()
    val _ = feed(s, TouchDown(), 100, 50, 60)
    val early = none(feed(s, TouchTick(), 499, 0, 0))
    val held = is(feed(s, TouchTick(), 500, 0, 0), 2, 50, 60)
    val moves = none(feed(s, TouchMove(), 520, 50, 300))
    val leaves = none(feed(s, TouchUp(), 540, 50, 300))
    val _ = feed(s, TouchDown(), 600, 1, 2)
    val again = is(feed(s, TouchUp(), 620, 1, 2), 1, 1, 2)
in
    check("a hold", early andalso held)
        + check("a held finger moves nothing", moves andalso leaves)
        + check("the next one is new", again)
end

fn pulls(): Nat = let
    var s: TouchState = touch_rest()
    val _ = feed(s, TouchDown(), 0, 100, 500)
    val begins = is(feed(s, TouchMove(), 20, 100, 480), 3, 100, 500)
    val goes = is(feed(s, TouchMove(), 40, 101, 470), 4, 101, 470)
    val still = none(feed(s, TouchTick(), 2000, 0, 0))
    val leaves = is(feed(s, TouchUp(), 2000, 101, 470), 5, 101, 470)
    val _ = feed(s, TouchDown(), 3000, 10, 10)
    val _ = feed(s, TouchMove(), 3010, 10, 40)
    val taken = is(feed(s, TouchLost(), 3020, 0, 0), 5, 10, 40)
in
    check("a pull", begins andalso goes andalso still andalso leaves)
        + check("a pull the system takes", taken)
end

(* The glide by ticks of dt until it ends: where it is then, and whether it went one way only. *)
fun glide{n:nat | n <= 2000} .<n>. (
    s: &TouchState >> _,
    at: TouchTime,
    dt: [d:pos | d <= 200] int(d),
    y: Px,
    n: int(n)
): @(Px, bool) =
    if n = 0 then
        @(y, false)
    else if at > 100000000 then
        @(y, false)
    else let
        val g = feed(s, TouchTick(), at + dt, 0, 0)
        val k = code(g.kind)
    in
        if k = 5 then
            @(g.y, g.y <= y)
        else if k = 4 then
            if g.y < y then
                glide(s, at + dt, dt, g.y, n - 1)
            else
                @(g.y, false)
        else if k = 0 then
            glide(s, at + dt, dt, y, n - 1)
        else
            @(y, false)
    end

(* Thrown up at 1000 pixels a second from y = 300. *)
fn thrown(s: &TouchState >> _): bool = let
    val _ = feed(s, TouchDown(), 0, 100, 500)
    val _ = feed(s, TouchMove(), 50, 100, 450)
    val _ = feed(s, TouchMove(), 100, 100, 400)
    val _ = feed(s, TouchMove(), 150, 100, 350)
    val g = feed(s, TouchUp(), 200, 100, 300)
in
    is(g, 4, 100, 300) andalso touch_due(s, touch_rules(), 200) = 2
end

(* A finger whose last way came late, in one piece with its leaving. *)
fn throws_late(): bool = let
    var s: TouchState = touch_rest()
    val _ = feed(s, TouchDown(), 0, 100, 500)
    val _ = feed(s, TouchMove(), 50, 100, 450)
    val g = feed(s, TouchUp(), 150, 100, 350)
in
    is(g, 4, 100, 350) andalso touch_due(s, touch_rules(), 150) = 2
end

fn far_enough(y: Px): bool = y <= ~10 andalso y >= ~25

fn glides(): Nat = let
    var s: TouchState = touch_rest()
    val a = thrown(s)
    val @(fine, one_way) = glide(s, 200, 8, 300, 2000)
    val b = thrown(s)
    val @(coarse, one_way2) = glide(s, 200, 33, 300, 2000)
    val () = println!("event=touch_glide fine=", fine, " coarse=", coarse)
    val c = thrown(s)
    val _ = feed(s, TouchTick(), 220, 0, 0)
    val caught = none(feed(s, TouchDown(), 230, 100, 200))
    val no_tap = none(feed(s, TouchUp(), 240, 100, 200))
    val d = thrown(s)
    val _ = feed(s, TouchDown(), 230, 100, 200)
    val on = is(feed(s, TouchMove(), 250, 100, 180), 3, 100, 200)
in
    check("thrown", a andalso b andalso c andalso d)
        + check(
            "a glide goes about a third of a second's way",
            far_enough(fine) andalso far_enough(coarse)
        )
        + check("thrown by a late message", throws_late())
        + check("and never back", one_way andalso one_way2)
        + check("a finger stops it", caught andalso no_tap)
        + check("and moves the page on", on)
end

fn twos(): Nat = let
    var s: TouchState = touch_rest()
    val _ = feed(s, TouchDown(), 0, 100, 500)
    val begins = none(feed(s, TouchTwo(), 10, 200, 0))
    val little = none(feed(s, TouchTwo(), 20, 210, 0))
    val wider = is(feed(s, TouchTwo(), 30, 225, 0), 6, 100, 500)
    val closer = is(feed(s, TouchTwo(), 40, 200, 0), 7, 100, 500)
    val leaves = none(feed(s, TouchUp(), 50, 100, 500))
    val _ = feed(s, TouchDown(), 100, 10, 10)
    val _ = feed(s, TouchMove(), 110, 10, 40)
    val ends = is(feed(s, TouchTwo(), 120, 90, 0), 5, 10, 40)
in
    check("two fingers", begins andalso little andalso wider andalso closer andalso leaves)
        + check("a second finger ends a pull", ends)
end

fn odd_ones(): Nat = let
    var s: TouchState = touch_rest()
    val far = PX_MAX_VALUE
    val _ = feed(s, TouchDown(), 2147483647, ~far, ~far)
    val back = is(feed(s, TouchMove(), 0, far, far), 3, ~far, ~far)
    val left = code((feed(s, TouchUp(), 5, far, far)).kind)
    val () = s := touch_rest()
    val up = none(feed(s, TouchUp(), 5, 1, 1))
    val move = none(feed(s, TouchMove(), 5, 1, 1))
    val first = none(feed(s, TouchTwo(), 5, 0, 0))
    val second = none(feed(s, TouchTwo(), 6, 0, 0))
    val two = first andalso second
    val own = touch_rules_of(0, ~5)
    val told = touch_rules_of(16, 500)
in
    check(
        "the clock starts anew and the edges of the plane",
        back andalso (left = 4 orelse left = 5)
    )
        + check("no finger was down", up andalso move andalso two)
        + check("rules that are none", own.slop = 8 andalso own.hold = 400)
        + check("rules", told.slop = 16 andalso told.hold = 500)
end

implement main0() = let
    val errors = taps() + holds() + pulls() + glides() + twos() + odd_ones()
    val () = println!("event=touch_contracts errors=", errors)
in
    if errors > 0 then exit(1) else ()
end
