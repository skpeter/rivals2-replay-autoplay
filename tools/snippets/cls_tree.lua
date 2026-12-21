for _,path in ipairs(_G.PATHS) do
  local cls = StaticFindObject(path) or LoadAsset(path)
  local s = {"== "..path}
  local c = cls
  while c and c:IsValid() and c:GetFName():ToString() ~= "UserWidget" do
    c:ForEachFunction(function(f) local n=f:GetFName():ToString(); if not n:find("^ExecuteUbergraph") then local a={} f:ForEachProperty(function(q) local m=q:GetFName():ToString(); if not m:find("^CallFunc") and not m:find("^K2Node") and not m:find("^Temp") then a[#a+1]=m end end) s[#s+1]="fn "..c:GetFName():ToString()..":"..n.."("..table.concat(a,",")..")" end end)
    c:ForEachProperty(function(p) local t = p:GetClass():GetFName():ToString(); if t=="ObjectProperty" then pcall(function() t = p:GetPropertyClass():GetFName():ToString() end) end; s[#s+1]="  "..p:GetFName():ToString().." "..t end)
    c = c:GetSuperStruct()
  end
  print(table.concat(s,"\n"))
end
