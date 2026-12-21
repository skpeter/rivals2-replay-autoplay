local rs = FindFirstOf("RivalsReplaySubsystem")
local last = math.floor((rs:GetReplayEndTime() - rs:GetReplayStartTime()) * 60 / 1000)
local s = {"frame "..rs:GetCurrentReplayFrame().."/"..last}
for _,w in ipairs(FindAllOf("WBP_HUD_PlayerSlot_C") or {}) do
  if w.bIsOwnerEntityActive and w:IsVisible() then s[#s+1] = w.PlayerIndex..":"..w.CharacterName:ToString().." st="..w.StockCount.." dmg="..w.Damage end
end
print(table.concat(s, "  "))
