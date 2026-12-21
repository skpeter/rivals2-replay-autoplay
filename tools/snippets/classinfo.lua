-- usage: set _G.CI = {"/Script/Rivals2.X", ...} before, or edit list
for _,cn in ipairs(_G.CI or {}) do
  local c = StaticFindObject(cn)
  if c and c:IsValid() then
    local s = {}
    c:ForEachProperty(function(p) s[#s+1] = p:GetFName():ToString()..":"..p:GetClass():GetFName():ToString() end)
    c:ForEachFunction(function(f) local a = {} f:ForEachProperty(function(p) a[#a+1]=p:GetFName():ToString() end) s[#s+1] = "fn "..f:GetFName():ToString().."("..table.concat(a,",")..")" end)
    local sup = c:GetSuperStruct(); print("== "..cn.." : "..(sup:IsValid() and sup:GetFName():ToString() or "?").."\n  "..table.concat(s, "\n  "))
  else print("missing", cn) end
end
