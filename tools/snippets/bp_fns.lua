-- functions + object props of the class of first live object named _G.OBJ (only the class itself, not supers)
local o = FindFirstOf(_G.OBJ); local c = o:GetClass(); local s = {}
c:ForEachFunction(function(f) s[#s+1]="fn "..f:GetFName():ToString() end)
c:ForEachProperty(function(p) s[#s+1]="  "..p:GetFName():ToString() end)
print(c:GetFullName().."\n"..table.concat(s, "\n"))
