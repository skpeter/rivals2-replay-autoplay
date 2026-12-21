for _,tl in ipairs(FindAllOf("WBP_ReplayTimelineBase_C") or {}) do
  if tl:IsValid() then
    local s = tl:GetFName():ToString().." inVP="..tostring(tl:IsInViewport()).." vis="..tl:GetVisibility()
    for _,n in ipairs({"BP_TimelineCanvas","BP_HotkeySwitcher","BP_IconCanvasPanel"}) do pcall(function() s = s.." "..n.."="..tl[n]:GetVisibility() end) end
    pcall(function() s = s.." opacity="..tl:GetRenderOpacity() end)
    print(s)
  end
end
