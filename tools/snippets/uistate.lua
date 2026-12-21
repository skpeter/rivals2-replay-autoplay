-- prints HUD / timeline / pause related widgets and whether they're on screen
local function st(o) local s = "" pcall(function() s = s.." vis="..o:GetVisibility() end) pcall(function() s = s.." inVP="..tostring(o:IsInViewport()) end) pcall(function() s = s.." shown="..tostring(o:IsVisible()) end) return s end
for _,cn in ipairs({"WBP_HUD_Base_C","ReplayTimeline","PauseMenuWidget","PauseMenuPopup","TimerHUDWidget","RivalsHUD","HUD"}) do
  for _,o in ipairs(FindAllOf(cn) or {}) do
    if o:IsValid() and not o:GetFullName():find("Default__") then print(cn, o:GetFullName():sub(-70), st(o)) end
  end
end
local gi = FindFirstOf("RivalsGameInstance"); print("replay", gi:IsReplayMode(), "pause visible?", pcall(function() return gi.bIsPauseMenuVisible end))
