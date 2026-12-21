staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

(* Interpreted FeatureParams (OpenType 1.9.1): 'size' (five uint16 values),
   stylistic sets ss01-ss20 (minor version and UI label) and character
   variants cv01-cv99 (format 0). Absent tables stay ParamsAbsent; registered
   tags with malformed data are rejected; other tags are ParamsOpaque. *)
datavtype OtFeatureParams =
    | ParamsSize of @{
          design = natLte(65535),
          subfamily = natLte(65535),
          name = natLte(65535),
          rangeStart = natLte(65535),
          rangeEnd = natLte(65535)
      }
    | ParamsStylistic of @{version = natLte(65535), name = natLte(65535)}
    | ParamsVariant of @{
          label = natLte(65535),
          tooltip = natLte(65535),
          sample = natLte(65535),
          named = natLte(65535),
          first = natLte(65535),
          charCount = natLte(65535)
      }
    | ParamsOpaque
    | ParamsAbsent

datavtype OtFeatureParamsRead =
      FeatureParamsAccepted of OtFeatureParams
    | FeatureParamsRejected of OtError

fun ot_feature_params_parse(b: !Buf, tag: OtTag, params: OtChild):<1> OtFeatureParamsRead
fun ot_feature_params_dispose(params: OtFeatureParams):<> void
fun ot_feature_params_parse_n{n:nat}(
    b: !BufN(n),
    tag: OtTag,
    params: OtChildOf(n)
):<1> OtFeatureParamsRead
