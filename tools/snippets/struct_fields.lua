-- print fields of struct/array-inner of property _G.PROP on class _G.CLS (recursive 1 level)
local function dump(st, ind, depth)
  st:ForEachProperty(function(p)
    local pc = p:GetClass():GetFName():ToString(); local extra = ""
    local inner = nil
    if pc == "StructProperty" then inner = p:GetStruct() end
    if pc == "ArrayProperty" then local ip = p:GetInner(); local ipc = ip:GetClass():GetFName():ToString(); extra = " of "..ipc; if ipc=="StructProperty" then inner = ip:GetStruct() end end
    if pc == "EnumProperty" or pc == "ByteProperty" then local ok,e = pcall(function() return p:GetEnum() end); if ok and e and e:IsValid() then extra = " "..e:GetFName():ToString() end end
    if pc == "ObjectProperty" or pc=="SoftObjectProperty" or pc=="ClassProperty" then local ok,c = pcall(function() return p:GetPropertyClass() end); if ok and c and c:IsValid() then extra=" "..c:GetFName():ToString() end end
    print(ind..p:GetFName():ToString().." ["..pc..extra..(inner and (" "..inner:GetFName():ToString()) or "").."]")
    if inner and depth > 0 then dump(inner, ind.."    ", depth-1) end
  end)
end
for _,pair in ipairs(_G.TARGETS) do
  local c = StaticFindObject(pair[1])
  c:ForEachProperty(function(p) if p:GetFName():ToString()==pair[2] then print("== "..pair[1].."."..pair[2]); local pc=p:GetClass():GetFName():ToString()
    local st = pc=="StructProperty" and p:GetStruct() or (pc=="ArrayProperty" and p:GetInner():GetStruct())
    dump(st, "  ", _G.DEPTH or 1) end end)
end
