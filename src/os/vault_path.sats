(* Vault-relative link targets (embeds, images). Pure ATS2 over the fs.sats
   directory and existence probes. *)
staload "mem.sats"

(* Directory levels searched below the vault for a bare file name. *)
#define VAULT_SEARCH_DEPTH 12
(* Subdirectories remembered per directory for the next level. *)
#define VAULT_SEARCH_FANOUT 64

(* First existing of: rel as given, vault/rel, vault/rel.md, then a
   case-insensitive search below the vault for rel's last component (or that
   component + ".md"), skipping hidden entries. Without a match dst becomes
   vault/rel ("." when the vault is empty), the path a new file would get. *)
fun vault_resolve(vault: !Buf, rel: !Buf, dst: &Buf >> _): void
(* vault/sub + rel without its leading '/', when that file exists. *)
fun vault_media_file(vault: !Buf, sub: string, rel: !Buf, dst: &Buf >> _): bool
