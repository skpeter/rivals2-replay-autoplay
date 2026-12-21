-- records UI screen changes + new viewport widgets into _G.TR (read with print(table.concat(_G.TR,"\n")))
_G.TR = {}
if not _G.TRACER_ON then
  _G.TRACER_ON = true
  local last, lastVP = "", {}
  LoopAsync(200, function()
    ExecuteInGameThread(function()
      pcall(function()
        local u = FindFirstOf("RivalsUIManagerSubsystem")
        local cs = u.CurrentScreen
        local s = (cs:IsValid() and cs:GetClass():GetFName():ToString() or "nil").." state="..u:GetCurrentMenuState()
        local p = u:GetCurrentPopup(); s = s.." popup="..((p and p:IsValid()) and p:GetClass():GetFName():ToString() or "nil")
        local gi = FindFirstOf("RivalsGameInstance"); s = s.." replay="..tostring(gi:IsReplayMode())
        local w = FindFirstOf("World"); s = s.." world="..(w and w:GetFName():ToString() or "?")
        if s ~= last then table.insert(_G.TR, os.date("%H:%M:%S").." "..s); last = s end
        local vp = {}
        for _,o in ipairs(FindAllOf("UserWidget") or {}) do
          local ok, iv = pcall(function() return o:IsInViewport() end)
          if ok and iv then local n = o:GetClass():GetFName():ToString(); vp[n] = true; if not lastVP[n] then table.insert(_G.TR, os.date("%H:%M:%S").."   +vp "..n) end end
        end
        for n in pairs(lastVP) do if not vp[n] then table.insert(_G.TR, os.date("%H:%M:%S").."   -vp "..n) end end
        lastVP = vp
      end)
    end)
    return false
  end)
end
print("tracer on")
