local gi = FindFirstOf("RivalsGameInstance"); local rs = FindFirstOf("RivalsReplaySubsystem")
if gi:IsReplayMode() and not rs:IsLoadingReplay() and rs:GetCurrentReplayMs() > 0 then
  local e = rs:GetReplayEndTime(); local f = rs:GetReplayFilename():ToString():sub(1,16)
  if _G.SEEKED ~= f then _G.SEEKED = f; rs:SeekReplay(e - 8000); print("seeked", f) else print("ms", rs:GetCurrentReplayMs(), "end", e, f) end
else print("not playing", gi:IsReplayMode()) end
