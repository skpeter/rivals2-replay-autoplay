#!/bin/bash
# deploy.sh [--dev]  copy the mod into the game. --dev turns on the file REPL (cmd.lua -> out.txt) used by repl.sh
P="$(cd "$(dirname "$0")/.." && pwd)"
G="${RIVALS2_WIN64:-/c/Program Files (x86)/Steam/steamapps/common/Rivals 2/Rivals2/Binaries/Win64}/ue4ss/Mods/ReplayAutoPlay/Scripts"
mkdir -p "$G"
if [ "$1" = "--dev" ]; then
  sed 's/DevREPL              = false,/DevREPL              = true, /' "$P/mod/ReplayAutoPlay/Scripts/main.lua" > "$G/main.lua"; echo "deployed (dev REPL on)"
else
  cp "$P/mod/ReplayAutoPlay/Scripts/main.lua" "$G/main.lua"; echo "deployed"
fi
