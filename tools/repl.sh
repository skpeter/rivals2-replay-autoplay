#!/bin/bash
# usage: repl.sh file.lua   or  echo code | repl.sh
M="/c/Program Files (x86)/Steam/steamapps/common/Rivals 2/Rivals2/Binaries/Win64/ue4ss/Mods/ReplayAutoPlay"
rm -f "$M/out.txt"
if [ -n "$1" ]; then cp "$1" "$M/cmd.tmp"; else cat > "$M/cmd.tmp"; fi
mv "$M/cmd.tmp" "$M/cmd.lua"
for i in $(seq 1 ${TIMEOUT:-120}); do
  if [ -f "$M/out.txt" ]; then cat "$M/out.txt"; echo; exit 0; fi
  sleep 0.5
done
echo "TIMEOUT (game not running / mod not loaded?)"; rm -f "$M/cmd.lua"; exit 1
