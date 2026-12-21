local o = FindFirstOf(_G.OBJ); local c = o:GetClass(); local s = {}
while c and c:IsValid() and c:GetFName():ToString() ~= "UserWidget" do
  c:ForEachProperty(function(p) local n=p:GetFName():ToString(); if n:lower():find(_G.P) then local v = o[n]; s[#s+1]=n.." = "..((type(v)=="userdata" and v.IsValid and v:IsValid()) and v:GetClass():GetFName():ToString() or tostring(v)) end end)
  c:ForEachFunction(function(f) local n=f:GetFName():ToString(); if n:lower():find(_G.P) then s[#s+1]="fn "..n end end)
  c = c:GetSuperStruct()
end
print(table.concat(s, "\n"))
