(* What surf_gl_wl decides about numbers alone: which card a device number names and where its render node is
   (card_node.sats), and which places of the window are open (card_places.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "win_wl/wl_surface.sats"
staload "surf_gl_wl/card_node.sats"
staload "surf_gl_wl/card_places.sats"

(* One failed check, named. *)
fn check(what: string, ok: bool): [x:nat | x <= 1] int(x) = let
    val () =
        if ok then
            ()
        else
            println!("event=check status=failed what=", what)
in
    test_miss(ok)
end

(* dev_t as makedev of the C library puts it together: the values are of its own (stat -c %d, and makedev). *)
fn numbers_are(device: Wide, major: int, minor: int): bool =
    if device_major(device) = major then
        device_minor(device) = minor
    else
        false

fn path_is(path: Buf, wanted: string): bool = let
    val same = (buf_cstr(path) = wanted): bool
    val () = buf_free(path)
in
    same
end

(* The place that is open when the ones named are shown. *)
fn open_is(first: bool, second: bool, third: bool, fourth: bool, wanted: int): bool =
    place_open(@{first = first, second = second, third = third, fourth = fourth}) = wanted

fun places_wrong{i:nat | i <= FRAME_PLACES} .<FRAME_PLACES-i>. (i: int(i), wrong: Nat): Nat =
    if i < FRAME_PLACES then let
        val shown = @{first = i = 0, second = i = 1, third = i = 2, fourth = i = 3}: PlacesShown
        val here = check("place_shown", place_is_shown(shown, i))
        val next = (if i < 3 then i + 1 else 0): FramePlace
        val beside = check("place_beside", ~place_is_shown(shown, next))
    in
        places_wrong(i + 1, wrong + here + beside)
    end else
        wrong

implement main() = let
    (* the render nodes of two cards, and the other node of the first *)
    val wrong = check("device_226_128", numbers_are(0xE280ULL, 226, 128))
    val wrong = wrong + check("device_226_129", numbers_are(0xE281ULL, 226, 129))
    val wrong = wrong + check("device_226_1", numbers_are(0xE201ULL, 226, 1))
    val wrong = wrong + check("device_none", numbers_are(0ULL, 0, 0))
    (* a minor of more than 8 bits lies above the major: 226:1000 and 226:1048575 *)
    val wrong = wrong + check("device_226_1000", numbers_are(0x30E2E8ULL, 226, 1000))
    val wrong = wrong + check("device_last_minor", numbers_are(0xFFF0E2FFULL, 226, 1048575))
    val wrong = wrong + check("device_last_major", numbers_are(0xFFF00ULL, 4095, 0))
    val wrong =
        wrong
            + check(
                "path_of_card",
                path_is(node_of_card(0xE280ULL, 128), "/sys/dev/char/226:128/device/drm/renderD128")
            )
    val wrong =
        wrong
            + check(
                "path_of_card_long",
                path_is(
                    node_of_card(0xFFFFFFFFULL, 191),
                    "/sys/dev/char/4095:1048575/device/drm/renderD191"
                )
            )
    val wrong =
        wrong
            + check(
                "path_of_no_card",
                path_is(node_of_card(0ULL, 130), "/sys/dev/char/0:0/device/drm/renderD130")
            )
    val wrong = wrong + check("path_of_node", path_is(node_path(129), "/dev/dri/renderD129"))
    val wrong = wrong + check("modifier_linear", modifier_usable(0ULL, 1))
    val wrong = wrong + check("modifier_two_planes", ~modifier_usable(5ULL, 2))
    val wrong = wrong + check("modifier_unknown", ~modifier_usable(5ULL, ~1))
    val wrong = wrong + check("modifier_no_plane", ~modifier_usable(5ULL, 0))
    val wrong = wrong + check("modifier_unsaid", ~modifier_usable(MODIFIER_UNSAID, 1))
    val wrong = wrong + check("state_empty", ~is_shown_state(PlaceEmpty()))
    val wrong = wrong + check("state_free", ~is_shown_state(PlaceFree()))
    val wrong = wrong + check("state_shown", is_shown_state(PlaceShown()))
    val wrong = wrong + check("open_all", open_is(false, false, false, false, 0))
    val wrong = wrong + check("open_second", open_is(true, false, true, false, 1))
    val wrong = wrong + check("open_third", open_is(true, true, false, false, 2))
    val wrong = wrong + check("open_last", open_is(true, true, true, false, 3))
    val wrong = wrong + check("open_none", open_is(true, true, true, true, ~1))
    val wrong = places_wrong(0, wrong)
    val live = mem_live()
    val wrong = wrong + check("memory", live = 0)
    val () = println!("event=card_contracts wrong=", wrong)
in
    if wrong = 0 then 0 else 1
end
