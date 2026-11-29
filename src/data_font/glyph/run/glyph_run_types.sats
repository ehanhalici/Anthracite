(* Stable numeric node IDs and source byte spans. Dead nodes never relocate
   their neighbours; the three native columns hold flat, allocation-free rows. *)
staload "data_font/opentype/definition/gdef_types.sats"

(* Size caps for hostile font input. They bound allocations and sums so the signed int arithmetic of the callers
   cannot overflow; they are not recursion fuel and never feed a decreasing metric. All equal 2^28. *)
macdef GLYPH_STORAGE_BYTES_LIMIT = 268435456 (* total bytes of one storage's three column sets *)
macdef GLYPH_COMPONENT_LIMIT = 268435456 (* sum of ligature components a node may accumulate *)
macdef GLYPH_RUN_OUTPUT_LIMIT = 268435456 (* glyph ids one multiple substitution may emit *)
macdef GLYPH_ALLOCATION_BYTES_LIMIT =
    268435456 (* bytes of auxiliary tables (stacks, windows, arenas, lookup maps) one pass may allocate *)
(* Work budget, not a recursion metric: the number of lookup/walk steps one lookup may spend on hostile font input
   before it is rejected as GlyphPassCapacity / PositionCapacity (tests rely on the rejection). Loops that spend it
   carry their own metric (the remaining count itself or the list length). *)
macdef GLYPH_WORK_BUDGET = 268435456

datatype GlyphSourceProperties =
      GlyphSourceRaw
    | GlyphSourceUnicode

datatype GlyphRunPhase(int) =
      RunNominal(0)
    | RunSubstitution(1)
    | RunPositioning(2)
    | RunFrozen(3)

datatype GlyphLife =
      GlyphVacant
    | GlyphLive
    | GlyphRemoved

datatype GlyphAssociation =
      Unassociated
    | LigatureOwner
    | LigatureMark
    | LigatureForward

datatype GlyphAttachment =
      AttachmentNone
    | AttachmentMark
    | AttachmentCursive

typedef GlyphCore = @{
    glyph = int,
    scalar = int,
    sourceStart = int,
    sourceEnd = int,
    cluster = int,
    mask = uint,
    association = GlyphAssociation,
    ligature = int,
    component = int,
    components = int,
    multiplied = bool,
    unicodeKind = GdefGlyphKind,
    ignorable = bool
}

(* A list link read out of a run: a node id, or -1 for "no neighbour" (end of the list). Nothing below -1 exists. *)
typedef GlyphLinkId = [j:int | j >= ~1] int(j)

typedef GlyphLinks = @{
    life = GlyphLife,
    previous = GlyphLinkId,
    next = GlyphLinkId
}

(* parent is the node id of the attachment parent, or -1 when there is none; nothing below -1 exists. *)
typedef GlyphPosition = @{
    xAdvance = int,
    yAdvance = int,
    xOffset = int,
    yOffset = int,
    attachment = GlyphAttachment,
    parent = GlyphLinkId,
    anchorX = int,
    anchorY = int
}

(* head and tail are node ids of the live list, or -1 while the run is empty; nothing below -1 exists. *)
typedef GlyphRunMeta = @{
    used = Nat,
    live = Nat,
    head = GlyphLinkId,
    tail = GlyphLinkId,
    font = int,
    glyphs = int,
    sourceLength = int,
    nextLigature = int,
    properties = GlyphSourceProperties
}

(* MetaRejected: a node id of an already validated table lies outside the run; the caller reports it. *)
datavtype GlyphMetaOutcome =
      MetaUpdated of GlyphRunMeta
    | MetaRejected

(* A node id proven below the storage count n. Plain int ids (links, node tables) cross into this type only
   through glyph_storage_node / glyph_run_live, which compare against n and report GlyphNodeAbsent otherwise. *)
typedef GlyphNode(n:int) = [i:nat | i < n] int(i)

(* A live node of n, or none: a flat record (no box), found => 0 <= at < n. A case on
   @{found=true,at=x} / @{found=false,at=_} proves x < n in the found branch. *)
typedef GlyphNodeRef(n:int) = [b:bool][i:int | (b && i >= 0 && i < n) || (~b && i == 0)] @{
    found = bool(b),
    at = int(i)
}

(* A stored link is a node below n or the sentinel -1; it is proven when written, so walkers never re-check its range. *)
typedef GlyphLink(n:int) = [j:int | ~1 <= j; j < n] int(j)

typedef GlyphStoredLinks(n:int) = @{
    life = GlyphLife,
    previous = GlyphLink(n),
    next = GlyphLink(n)
}

(* A link read, unboxed: @{at=true,node=i} with i < n; @{at=false,done=true} the end of the list;
   @{at=false,done=false} a broken link. Match with @{at=true,done=_,node=x} / @{at=false,done=true,node=_} /
   @{at=false,done=false,node=_}. *)
typedef GlyphLinkRef(n:int) = [a,e:bool][i:int | (a && i >= 0 && i < n) || (~a && i == 0)] @{
    at = bool(a),
    done = bool(e),
    node = int(i)
}

datavtype GlyphStorage(int) =
    {n:nat}{a,b,c:addr} GlyphStorage(n) of (
        int(n),
        arrayptr(GlyphCore, a, n),
        arrayptr(GlyphStoredLinks(n), b, n),
        arrayptr(GlyphPosition, c, n)
    )

datavtype GlyphRun(phase:int) =
    {n:nat} GlyphRun(phase) of (GlyphRunPhase(phase), GlyphRunMeta, GlyphStorage(n))

datatype GlyphEditStatus =
      GlyphUpdated
    | GlyphUnchanged
    | GlyphCapacity
    | GlyphNode
    | GlyphDomain
    | GlyphSource
    | GlyphOrder
    | GlyphAssociationError
    | GlyphOverflow

datavtype GlyphRunCreated =
      GlyphRunCreated of GlyphRun(0)
    | GlyphRunRejected of GlyphEditStatus

(* The node an edit touched: -1 when the edit changed no node (any status other than GlyphUpdated, and GlyphUpdated by
   glyph_run_reserve, which only grows storage). Nothing below -1 exists. *)
typedef GlyphEditNode = [r:int | r >= ~1] int(r)

datavtype GlyphRunEdit(phase:int) =
    GlyphRunEdited(phase) of (GlyphRun(phase), GlyphEditStatus, GlyphEditNode)

datatype GlyphViewKind =
      GlyphMissing
    | GlyphPresent

typedef GlyphView = @{
    kind = GlyphViewKind,
    core = GlyphCore,
    links = GlyphLinks,
    position = GlyphPosition
}

typedef GlyphSeed = @{
    glyph = int,
    scalar = int,
    sourceStart = int,
    sourceEnd = int,
    cluster = int,
    mask = uint
}

(* owner is -1 exactly when found is false; otherwise the node id of the ligature owner. *)
typedef GlyphAssociationView = @{
    found = bool,
    owner = GlyphLinkId,
    component = int,
    components = int
}

datatype GlyphAttachmentCheck =
      AttachmentValid
    | AttachmentInvalid
    | AttachmentCycle
