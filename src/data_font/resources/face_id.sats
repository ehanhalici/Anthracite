(* The id a face's shaping cache is registered under (font_registry_next, from 1 on), and the same
   read from a face that may have no cache yet (~1). Every table, run and plan of a face carries it,
   so a leaf of its own: the shaping layers name a face without its Font. *)
typedef FaceId = [i:pos] int(i)
typedef FaceIdRead = [i:int | i == ~1 || i >= 1] int(i)
