#include "data_text/arabic/marks/arabic_marks_internal.hats"

fn mark_prefix(previous: ArabicMarkState, ccc: NormCcc):<1> ArabicMarkPrefix =
    if ine(previous.ccc, ccc) then
        MarkPrefixOpen()
    else
        previous.gate

fn modifier_of(ccc: NormCcc):<1> ArabicMarkRole =
    case+ ccc of
    | 220 => MarkModifierBelow()
    | 230 => MarkModifierAbove()
    | _ => MarkOther()

fn open_role(ccc: NormCcc, modifier: ArabicMarkModifier):<1> ArabicMarkRole =
    case+ modifier of
    | MarkIsModifier() => modifier_of(ccc)
    | MarkNotModifier() => MarkOther()

fn role(state: ArabicMarkPrefix, ccc: NormCcc, modifier: ArabicMarkModifier):<1> ArabicMarkRole =
    if ieq(ccc, 33) then
        MarkShadda()
    else
        case+ state of
        | MarkPrefixClosed() => MarkOther()
        | MarkPrefixOpen() => open_role(ccc, modifier)

fn retained(role: ArabicMarkRole):<1> ArabicMarkPrefix =
    case+ role of
    | MarkModifierBelow() => MarkPrefixOpen()
    | MarkModifierAbove() => MarkPrefixOpen()
    | MarkShadda() => MarkPrefixClosed()
    | MarkOther() => MarkPrefixClosed()

implement arabic_mark_step(state, ccc, modifier) = let
    val selected = role(mark_prefix(state, ccc), ccc, modifier)
in
    @{state = @{ccc = ccc, gate = retained(selected)}, role = selected}
end

implement arabic_mark_role_code(role) =
    case+ role of
    | MarkModifierBelow() => '\000'
    | MarkModifierAbove() => '\001'
    | MarkShadda() => '\002'
    | MarkOther() => '\003'

implement arabic_mark_modifier_of(mcm, cp) =
    if property_value_of(mcm, cp) = 1 then
        MarkIsModifier()
    else
        MarkNotModifier()
