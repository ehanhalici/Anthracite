#!/bin/bash
# shots.sh TREE RUN SET DISPLAY : play steps_SET.txt and compare every screenshot with the reference pixels
V=$(cd "$(dirname "$0")"; pwd); D=$(realpath "${ANTHRACITE_VERIFY_DATA:-$V/../../.cache/verify}"); O=$2/shots_$3
XDOTOOL=$(bash "$V/tool.sh" xdotool xdotool) && IMPORT=$(bash "$V/tool.sh" import imagemagick) || exit 1
export XDOTOOL IMPORT; sig() { "${IMPORT%/*}/identify" -format '%#' "$1" 2>/dev/null; }
python3 "$V/drive.py" "$1" "$O" "$V/steps_$3.txt" ":$4.0" "$D/in/vault" || exit 1
n=0; e=0
for f in "$D/ref/shots/$3"/*.png; do
  n=$((n+1)); a=$(sig "$f"); b=$(sig "$O/shots/${f##*/}")
  if [ -n "$a" ] && [ "$a" = "$b" ]; then e=$((e+1)); else echo "FARK $O/shots/${f##*/}"; fi
done
echo "ekran $3 ayni=$e toplam=$n"; [ $n -gt 0 ] && [ $e = $n ]
