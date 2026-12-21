local n, s = 0, ""
for _,tl in ipairs(FindAllOf("WBP_ReplayTimelineBase_C") or {}) do if tl:IsValid() and tl:IsInViewport() then n = n + 1; s = s.." "..tl:GetFName():ToString():sub(-6).."(vis"..tl:GetVisibility()..")" end end
local u = FindFirstOf("RivalsUIManagerSubsystem"); local p = u:GetCurrentPopup()
local hud = u.CurrentScreen
print("timelines in viewport:", n, s, "| popup:", p and p:IsValid() and p:GetFName():ToString() or "nil", "| hud inVP:", hud:IsValid() and tostring(hud:IsInViewport()), "| state", u:GetCurrentMenuState())
