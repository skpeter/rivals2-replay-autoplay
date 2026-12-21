-- _G.CLS = "/Script/...", _G.F = lowercase substring list
local c = StaticFindObject(_G.CLS); local s = {}
while c and c:IsValid() do
  c:ForEachFunction(function(f) local n = f:GetFName():ToString(); local l = n:lower()
    for _,p in ipairs(_G.F) do if l:find(p,1,true) then local a = {} f:ForEachProperty(function(p2) a[#a+1]=p2:GetFName():ToString() end) s[#s+1]=c:GetFName():ToString()..":"..n.."("..table.concat(a,",")..")" break end end end)
  c = c:GetSuperStruct()
end
print(table.concat(s, "\n"))
