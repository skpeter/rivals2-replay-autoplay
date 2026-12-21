local function sig(c)
  local s = {}
  c:ForEachFunction(function(f) local a = {} f:ForEachProperty(function(q) local t=q:GetClass():GetFName():ToString(); if t=="ObjectProperty" then pcall(function() t=q:GetPropertyClass():GetFName():ToString() end) elseif t=="StructProperty" then pcall(function() t=q:GetStruct():GetFName():ToString() end) end; local n=q:GetFName():ToString(); if not n:find("^CallFunc") and not n:find("^K2Node") and not n:find("^Temp") then a[#a+1]=n..":"..t end end) s[#s+1]="  "..c:GetFName():ToString()..":"..f:GetFName():ToString().."("..table.concat(a,", ")..")" end)
  return table.concat(s, "\n")
end
print(sig(StaticFindObject("/Script/Rivals2.RivalsPlayerEntity")))
local r = LoadAsset("/Game/UI/Widgets/VersusScreen/WBP_Versus_PlayerSlot_Left.WBP_Versus_PlayerSlot_Left_C")
local icon = FindFirstOf("WBP_PlayerIconRenderer_C")
if icon then local c = icon:GetClass(); while c:IsValid() and c:GetFName():ToString() ~= "UserWidget" do print(sig(c)); c = c:GetSuperStruct() end end
