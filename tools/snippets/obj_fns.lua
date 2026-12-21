-- all functions (with supers up to UserWidget) of _G.O (a UObject) matching _G.F
local c = _G.O:GetClass(); local s = {c:GetFullName()}
while c and c:IsValid() and c:GetFName():ToString() ~= "UserWidget" do
  c:ForEachFunction(function(f) local n=f:GetFName():ToString() local l=n:lower() local hit = not _G.F
    for _,p in ipairs(_G.F or {}) do if l:find(p,1,true) then hit=true end end
    if hit then local a={} f:ForEachProperty(function(q) a[#a+1]=q:GetFName():ToString() end) s[#s+1]=c:GetFName():ToString()..":"..n.."("..table.concat(a,",")..")" end end)
  c:ForEachProperty(function(p) local n=p:GetFName():ToString(); if n:lower():find("cpu") or n:lower():find("slot") or n:lower():find("player") then s[#s+1]="  prop "..n end end)
  c = c:GetSuperStruct()
end
print(table.concat(s, "\n"))
