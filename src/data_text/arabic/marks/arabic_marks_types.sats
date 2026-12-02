staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"

datatype ArabicMarkRole =
      MarkModifierBelow
    | MarkModifierAbove
    | MarkShadda
    | MarkOther

(* Whether the scalar is one of the modifier combining marks of the property map. *)
datatype ArabicMarkModifier =
      MarkIsModifier
    | MarkNotModifier

datatype ArabicMarkPrefix =
      MarkPrefixOpen
    | MarkPrefixClosed

typedef ArabicMarkState = @{
    ccc = int,
    gate = ArabicMarkPrefix
}

typedef ArabicMarkStep = @{
    state = ArabicMarkState,
    role = ArabicMarkRole
}

typedef ArabicMarkUnit = @{
    scalar = int,
    start = int,
    finish = int
}

datavtype ArabicMarkResult =
      ArabicMarksReady of ScalarText
    | ArabicMarksRejected of NormalizationError
