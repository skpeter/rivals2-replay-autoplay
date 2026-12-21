local seen = {}
for _,o in ipairs(FindAllOf("ActionButtonDisplayer") or {}) do
  if o:IsValid() then
    local full = o:GetFullName()
    if full:find("Transient") then
      local owner = full:match("WidgetTree_%d+%.([%w_]+)%.WidgetTree") or full:match("%.([%w_]+)%.WidgetTree_%d+%.[%w_]+$") or "?"
      local a = o.ActionName:ToString()
      local k = "?" pcall(function() k = o.KeyToDisplay.KeyName:ToString() end)
      local key = a.."|"..k.."|"..owner
      if not seen[key] then seen[key]=true print(a, k, owner, full:match("([%w_]+)$")) end
    end
  end
end
