local u = FindFirstOf("RivalsUIManagerSubsystem")
local hud = u.CurrentScreen
if not hud:IsInViewport() then hud:AddToViewport(0) end
print("hud inVP", hud:IsInViewport())
