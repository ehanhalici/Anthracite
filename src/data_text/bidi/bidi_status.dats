#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_status.sats"

implement bidi_status_make(base) = StackBase(base)

implement bidi_status_level(status) =
    case+ status of
    | StackBase(level) => level
    | StackEntry(level, override, entry, rest) => level

implement bidi_status_override(status) =
    case+ status of
    | StackBase(level) => OverrideNone()
    | StackEntry(level, override, entry, rest) => override

implement bidi_status_isolate(status) =
    case+ status of
    | StackBase(level) => false
    | StackEntry(level, override, entry, rest) => (
            case+ entry of
            | IsolateEntry() => true
            | EmbeddingEntry() => false
        )

implement bidi_status_push(status, level, override, entry) = let
    val below = status
in
    status := StackEntry(level, override, entry, below)
end

implement bidi_status_pop_embedding(status) =
    case+ status of
    | ~StackBase(level) => status := StackBase(level)
    | ~StackEntry(level, override, entry, rest) => (
            case+ entry of
            | EmbeddingEntry() => status := rest
            | IsolateEntry() => status := StackEntry(level, override, entry, rest)
        )

fun pop_through{d:pos} .<d>. (
    status: &BidiStackOf(d) >> BidiStackOf(e)
):<!wrt> #[e:pos | e <= d] void =
    case+ status of
    | ~StackBase(level) => status := StackBase(level)
    | ~StackEntry(level, override, entry, rest) => (
            case+ entry of
            | IsolateEntry() => status := rest
            | EmbeddingEntry() => let
                    val () = status := rest
                in
                    pop_through(status)
                end
        )

implement bidi_status_pop_isolate(status) = pop_through(status)

implement bidi_new_level(status, direction) = let
    val level = bidi_status_level(status)
in
    case+ direction of
    | EmbedLeft() => if level % 2 = 0 then level + 2 else level + 1
    | EmbedRight() => if level % 2 = 0 then level + 1 else level + 2
end

implement bidi_override_class(status, original) =
    case+ bidi_status_override(status) of
    | OverrideNone() => original
    | OverrideLeft() => BL()
    | OverrideRight() => BR()

fun dispose_all{d:pos} .<d>. (status: BidiStackOf(d)):<> void =
    case+ status of
    | ~StackBase(level) => ()
    | ~StackEntry(level, override, entry, rest) => dispose_all(rest)

implement bidi_status_dispose(status) = dispose_all(status)
