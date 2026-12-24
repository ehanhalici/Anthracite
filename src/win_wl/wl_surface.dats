(* The gate between the Wayland window and the directory that draws in it (win_wl/wl_surface.sats), over the
   client's state (win_wl/wl_frames.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "os_posix/descriptor.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_descriptor.sats"
staload "win_wl/wl_frames.sats"
staload "win_wl/wl_link.sats"
staload "win_wl/wl_objects.sats"
staload "win_wl/wl_proto.sats"
staload "win_wl/wl_shared_memory.sats"
staload "win_wl/wl_surface.sats"
staload "win_wl/wl_wire.sats"
#include "foundation/checked_ix.hats"

(* ---- Places ---- *)

implement place_state(link, place) = let
    val+ @WIN_LINK(r) = link
    val state = row_state(r.client, place)
    val () = fold@(link)
in
    state
end

implement place_clear(link, place) = let
    val+ @WIN_LINK(r) = link
    val () = row_clear(r.client, place)
in
    fold@(link)
end

(* ---- Shared memory ---- *)

implement memory_open(link, words) =
    case+ shared_memory_open(words) of
    | ~SharedNone() => MemoryRefused()
    | ~SharedOpen(pixels, held, pf | at, fd) => let
            val+ @WIN_LINK(r) = link
            val name = pool_make(r.client, 4 * words)
        in
            if object_is(name) then let
                val () = descriptors_add(pf | r.leaving, fd)
                val () = fold@(link)
            in
                MemoryReady(MEMORY(pixels, held | at, words, name))
            end else let
                val () = fold@(link)
                val () = descriptor_close(pf | fd)
                val () = shared_memory_close(pixels, held | at, words)
            in
                MemoryRefused()
            end
        end

implement memory_close(link, memory) = let
    val+ ~MEMORY(pixels, held | at, words, name) = memory
    val () = shared_memory_close(pixels, held | at, words)
    val+ @WIN_LINK(r) = link
    val () = pool_drop(r.client, name)
in
    fold@(link)
end

implement place_share(size | link, place, memory, first, w, h) = let
    prval () = mul_pos_pos_pos(size)
    val+ MEMORY(_, _ | _, _, name) = memory
    val+ @WIN_LINK(r) = link
    val span = @{at = 4 * first, stride = 4 * w, size = @{w = w, h = h}}
    val there = row_from_pool(r.client, place, name, span)
    val () = fold@(link)
in
    there
end

(* ---- Buffers of the graphics card ---- *)

fn word_of_bits(bits: uint):<> Word = word_of(int_word(g0uint2int_uint_int(bits)))

fn bits_of(w: Word):<> uint = let
    val bits = w.bits
in
    g0int2uint_int_uint(bits)
end

fn wide_of(m: Modifier):<> Wide =
    g0uint_lor(
        g0uint_lsl(g0uint2uint_uint_ullint(bits_of(m.high)), 32),
        g0uint2uint_uint_ullint(bits_of(m.low))
    )

(* The low 32 bits, one after the other: nothing in the language takes a part of so long a number. *)
fun low_bits{k:nat | k <= 32} .<k>. (wide: Wide, k: int(k), bits: uint):<> uint =
    if k = 0 then
        bits
    else if g0uint_land(g0uint_lsr(wide, k - 1), 1ULL) = 0ULL then
        low_bits(wide, k - 1, bits)
    else
        low_bits(wide, k - 1, bits lor g0uint_lsl(1u, k - 1))

fn modifier_of(wide: Wide):<> Modifier =
    @{
        high = word_of_bits(low_bits(g0uint_lsr(wide, 32), 32, 0u)),
        low = word_of_bits(low_bits(wide, 32, 0u))
    }

implement card_learn(link, format) = let
    val+ @WIN_LINK(r) = link
    val asked = card_ask(r.client, word_of_bits(format))
    val learnt = (
        if ~asked then
            false
        else if link_reach(r, GoalCard()) then
            r.client.card.modifiers > 0
        else
            false
    ): bool
    val () = fold@(link)
in
    learnt
end

implement card_device(link) = let
    val+ @WIN_LINK(r) = link
    val device = wide_of(r.client.card.device)
    val () = fold@(link)
in
    device
end

implement card_modifiers(link) = let
    val+ @WIN_LINK(r) = link
    val n = r.client.card.modifiers
    val () = fold@(link)
in
    n
end

implement card_modifier(link, i) = let
    val+ @WIN_LINK(r) = link
    val modifier = wide_of(card_modifier_at(r.client, i))
    val () = fold@(link)
in
    modifier
end

implement place_card(pf | link, place, fd, buffer) = let
    val+ @WIN_LINK(r) = link
    val span = @{
        at = buffer.first,
        stride = buffer.stride,
        size = @{w = buffer.w, h = buffer.h},
        format = word_of_bits(buffer.format),
        modifier = modifier_of(buffer.modifier)
    }
in
    if row_from_card(r.client, place, span) then let
        val () = descriptors_add(pf | r.leaving, fd)
        val () = fold@(link)
    in
        true
    end else let
        val () = fold@(link)
        val () = descriptor_close(pf | fd)
    in
        false
    end
end

(* ---- A frame ---- *)

(* It goes out at once: nothing but the next wait would send it. *)
implement frame_show(link, place, parts, n) = let
    val+ @WIN_LINK(r) = link
    val fate = row_show(r.client, place, parts, n)
    val () = link_flush(r)
    val () = fold@(link)
in
    fate
end

implement frame_later(link) = let
    val+ @WIN_LINK(r) = link
    val () = row_later(r.client)
in
    fold@(link)
end

implement frame_is_retried(link) = let
    val+ @WIN_LINK(r) = link
    val retried = row_is_retried(r.client)
    val () = fold@(link)
in
    retried
end
