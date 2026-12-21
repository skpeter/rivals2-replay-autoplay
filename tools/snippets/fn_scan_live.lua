-- for each live object of the given base classes, print functions (whole hierarchy) matching _G.F
local s, done = {}, {}
for _,base in ipairs(_G.BASES) do
  local o = FindFirstOf(base)
  if o and o:IsValid() then
    local c = o:GetClass(); s[#s+1] = "## "..base.." -> "..c:GetFName():ToString()
    while c and c:IsValid() do
      local cn = c:GetFName():ToString()
      if not done[cn] then done[cn]=true
        c:ForEachFunction(function(f) local n=f:GetFName():ToString(); local l=n:lower()
          for _,p in ipairs(_G.F) do if l:find(p,1,true) then local a={} f:ForEachProperty(function(q) a[#a+1]=q:GetFName():ToString() end) s[#s+1]="  "..cn..":"..n.."("..table.concat(a,",")..")" break end end end)
      end
      c = c:GetSuperStruct()
    end
  end
end
print(table.concat(s, "\n"))
