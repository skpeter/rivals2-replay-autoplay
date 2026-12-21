local ls = FindFirstOf("RivalsLoadingSubsystem")
local prop = ls:GetClass():Reflection():GetProperty("LevelToLoadAfterUnload")
print("prop", prop and prop:GetFName():ToString())
local ptr = prop:ContainerPtrToValuePtr(ls)
local ok, e = pcall(function() return prop:ImportText("/Game/Maps/MainMenu/MainMenu.MainMenu", ptr, 0, ls) end)
print("import", ok, e)
local v = ls.LevelToLoadAfterUnload
local gi = FindFirstOf("RivalsGameInstance")
print(pcall(function() return gi:EndSessionDirect(v) end))
