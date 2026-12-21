#!/bin/bash
# g.sh KEY KEY ...   then screenshot
S="$(cd "$(dirname "$0")" && pwd)"
powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$S/key.ps1")" -KeyList "$(IFS=,; echo "${*:-NONE}")" >/dev/null
sleep ${WAIT:-1.5}
powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$S/shot.ps1")" "$(cygpath -w "$S/shot.png")" >/dev/null
echo shot
