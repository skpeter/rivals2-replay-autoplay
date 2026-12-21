#!/bin/bash
S="$(cd "$(dirname "$0")" && pwd)"
powershell -c "Get-Process Rivals2-Win64-Shipping -ErrorAction SilentlyContinue | Stop-Process -Force" ; sleep 3
powershell -c "Start-Process 'steam://rungameid/2217000'"
for i in $(seq 1 60); do
  if echo 'print(FindFirstOf("RivalsGameInstance") ~= nil)' | TIMEOUT=4 "$S/repl.sh" 2>/dev/null | grep -q true; then break; fi
  sleep 1
done
sleep 8
WAIT=2 "$S/g.sh" SPACE; sleep 2; WAIT=1 "$S/g.sh" SPACE; sleep 6
# wait until main menu extras tab exists
for i in $(seq 1 30); do
  r=$(echo 'local n=0; for _,o in ipairs(FindAllOf("MainMenuExtrasTab") or {}) do if o:GetFullName():find("Transient") then n=n+1 end end; print(n)' | TIMEOUT=4 "$S/repl.sh")
  [ "$r" != "0" ] && echo "menu ready ($r)" && break
  WAIT=0.5 "$S/g.sh" SPACE >/dev/null; sleep 2
done
