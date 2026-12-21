local gi = FindFirstOf("RivalsGameInstance"); local c = gi:GetClass(); local s = {}
while c:IsValid() and c:GetFName():ToString() ~= "GameInstance" do
  c:ForEachProperty(function(p) local n=p:GetFName():ToString(); local l=n:lower()
    if l:find("session") or l:find("result") or l:find("victory") or l:find("mvp") or l:find("state") or l:find("winner") or l:find("match") then
      local ok,v = false; local t = ""; local pc = p:GetClass():GetFName():ToString(); if pc=="IntProperty" or pc=="BoolProperty" or pc=="ByteProperty" or pc=="EnumProperty" or pc=="FloatProperty" or pc=="ObjectProperty" then ok,v = pcall(function() return gi[n] end) end
      if ok then if type(v)=="userdata" then t = (v.IsValid and v:IsValid()) and v:GetFullName():sub(1,100) or p:GetClass():GetFName():ToString() else t = tostring(v) end end
      s[#s+1] = c:GetFName():ToString().."."..n.." ["..p:GetClass():GetFName():ToString().."] = "..t end end)
  c = c:GetSuperStruct()
end
print(table.concat(s, "\n"))
