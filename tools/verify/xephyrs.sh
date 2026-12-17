#!/bin/bash
# xephyrs.sh : make sure Xephyr :5 (tests), :6 and :7 (screenshot runs) are up. They are never closed:
# they stay open between runs, so the user can park them on a spare workspace.
xd=$(bash "$(dirname "$0")/tool.sh" xdotool xdotool) || exit 1
up() { DISPLAY=:$1.0 timeout 5 "$xd" getdisplaygeometry 2>/dev/null; }
for d in 5 6 7; do
  if [ -z "$(up $d)" ]; then
    DISPLAY=:0 setsid nohup Xephyr :$d -screen 1600x1000 -ac -glamor -title "Xephyr :$d" > /dev/null 2>&1 < /dev/null &
    for _ in $(seq 25); do sleep 0.2; [ -n "$(up $d)" ] && break; done
  fi
  [ "$(up $d)" = "1600 1000" ] || { echo "XEPHYR :$d HAZIR DEGIL"; exit 1; }
done
