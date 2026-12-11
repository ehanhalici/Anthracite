implement widget_look(active, hover) =
    if is_on(active) then
        LookActive()
    else if is_on(hover) then
        LookHover()
    else
        LookIdle()

implement look_color(look, active, hover, idle) =
    case+ look of
    | LookActive() => active
    | LookHover() => hover
    | LookIdle() => idle
