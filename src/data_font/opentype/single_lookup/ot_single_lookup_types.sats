staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
datatype OtSingleEnvelope = SingleDirect | SingleExtended
typedef OtSingleHeader = @{span=OtSpan,envelope=OtSingleEnvelope,flags=OtLookupFlags,count=natLte(65535),floor=int,markSet=natLte(65535)}
datavtype OtSingleHeaderRead = SingleHeaderAccepted of OtSingleHeader | SingleHeaderRejected of OtError
datavtype OtSingleTables(int,int) = {n:nat}{i:nat | i <= n}{l:addr} OtSingleTables(n,i) of
  (arrayptr(GsubSingleInfo,l,n),int(n),int(i))
datavtype OtSingleTablesRead = {n:nat} SingleTablesAccepted of OtSingleTables(n,n) | SingleTablesRejected of OtError
datavtype OtSingleLookup = {n,g:nat} OtSingleLookup of (OtSingleHeader,int(g),OtSingleTables(n,n))
datavtype OtSingleLookupRead = SingleLookupAccepted of OtSingleLookup | SingleLookupRejected of OtError
