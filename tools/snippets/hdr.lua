local rs = FindFirstOf("RivalsReplaySubsystem")
local fn = rs:GetReplayFilename():ToString()
local h = rs:GetReplayHeaderData(fn .. ".rpl")
print(fn, type(h))
if type(h) == "table" then
  for k,v in pairs(h) do print(" ", k, type(v), tostring(v)) end
  local pd = h.PlayerData
  if type(pd)=="table" then for i,e in ipairs(pd) do print("  pd", i, e.PlayerSlot, e.Character and e.Character:GetFName():ToString(), e.Skin and e.Skin:GetFName():ToString(), e.ColorSlot) end end
end
