(* Vault-relative link targets (embeds, images). Pure ATS2 over the fs.sats
   directory and existence probes. *)
staload "mem.sats"
staload "effect/need.sats"

(* Directory levels searched below the vault for a bare file name. *)
#define VAULT_SEARCH_DEPTH 12
(* Subdirectories remembered per directory for the next level. *)
#define VAULT_SEARCH_FANOUT 64

(* Whether the search below the vault saw every directory it met to its end: the first one that could
   not be opened, or whose listing broke off, is the reason of a cut (what it did not tell of was not
   searched). *)
datavtype VaultSearch =
    | VaultSearchWhole of ()
    | VaultSearchCut of IngressError
    (* cut, and nothing was found: what was not searched may hold it *)
    | VaultSearchUntold of IngressError

(* A link names something inside the vault: a path from its root (a leading '/' means the
   same), or a full path that starts with the vault's own. dst is empty for a link that
   may not be used: one that leaves the vault ("..") or names a hidden entry (a leading
   '.'). Otherwise the first existing of vault/rel, vault/rel.md, then a case-insensitive
   search below the vault for rel's last component (or that component + ".md"), skipping
   hidden entries. Without a match dst becomes vault/rel, the path a new file would get; empty when
   the search was cut (VaultSearchUntold), as the file may be there after all.
   With an empty vault there is no root to stay under: rel as given, else "./rel". *)
fun vault_resolve(vault: !Buf, rel: !Buf, dst: &Buf >> _):<1> VaultSearch
(* vault/sub + rel without its leading '/', when that file exists and rel is a link that
   may be used. *)
fun vault_media_file(vault: !Buf, sub: string, rel: !Buf, dst: &Buf >> _):<1> bool
