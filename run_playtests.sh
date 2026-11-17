#!/bin/bash
# Lets bot crews play whole games without graphics and prints one line per game.
# Usage: ./run_playtests.sh [games per crew]     (default 3; four games run at a time)
# Crews: d = diligent bot, l = lazy bot, w = bot that wants to wake Jesus early,
# i = a player who does nothing (with a player aboard, the bots do not steer).
cd "$(dirname "$0")" || exit 1
games=${1:-3}
for crew in d,d,d,d i,d,d,d l,l,l,l i,i,i,i d,d,d,w; do
  for seed in $(seq 1 "$games"); do
    (SEED=$seed CREW=$crew LIMIT=900 timeout 1200 "${GODOT:-godot}" --headless --fixed-fps 60 --path . \
      -s tests/playtest.gd 2>&1 | grep -E "RESULT|SCRIPT ERROR") &
    while [ "$(jobs -rp | wc -l)" -ge 4 ]; do sleep 1; done
  done
done
wait
