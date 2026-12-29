#!/bin/bash
# perf.sh [seconds]  frame times of the running game, with the mod's code on and then off (needs the dev build)
# Run it in a real match. The mod must not add slow frames: "on" should look like "off".
S="$(cd "$(dirname "$0")" && pwd)"; N="${1:-20}"
measure() { "$S/repl.sh" "$S/snippets/frame_rec.lua" >/dev/null || exit 1; sleep "$N"; echo "== mod $1"; "$S/repl.sh" "$S/snippets/frame_report.lua"; }
echo '_G.ReplayAutoPlay.bypass = false' | "$S/repl.sh" >/dev/null || { echo "game not running, or not the dev build"; exit 1; }
measure on
echo '_G.ReplayAutoPlay.bypass = true' | "$S/repl.sh" >/dev/null
measure off
echo '_G.ReplayAutoPlay.bypass = false' | "$S/repl.sh" >/dev/null
