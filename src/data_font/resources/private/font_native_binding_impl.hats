(* Included only by Font's singular representation owner. No second assume. *)
fun native_registry(slot: !Option_vt(NativeShapeCache)):<!ntm> FaceIdRead =
    case+ slot of
    | None_vt() => ~1
    | Some_vt(cache) => let
            val+ NativeShapeCache(m, sub, pos, key, plans) = cache
        in
            key.font
        end

implement font_native_current(f, face) =
    case+ f of
    | @FONT(s) => let
            val token: FontNativeToken =
                case+ face of
                | GlyphPrimaryFace() => @{
                        face = face,
                        font = native_registry(s.native_primary),
                        generation = s.native_generation
                    }
                | GlyphFallbackFace() => @{
                        face = face,
                        font = native_registry(s.native_fallback),
                        generation = s.native_fb_generation
                    }
                | GlyphSymbolFace() => @{
                        face = face,
                        font = native_registry(s.native_symbol),
                        generation = s.native_sy_generation
                    }
                | GlyphEmojiFace() => @{
                        face = face,
                        font = native_registry(s.native_emoji),
                        generation = s.native_em_generation
                    }
            prval () = fold@(f)
        in
            token
        end
