#!/bin/bash
# tool.sh NAME ATTR : path of a program; from PATH, else from the nixpkgs attribute ATTR
command -v "$1" && exit 0
p=$(nix-build '<nixpkgs>' --no-out-link -A "$2" 2>/dev/null | head -1)
[ -x "$p/bin/$1" ] && echo "$p/bin/$1" || { echo "$1 bulunamadi" >&2; exit 1; }
