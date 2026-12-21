-- lists UserWidgets currently added to the viewport
for _,o in ipairs(FindAllOf("UserWidget") or {}) do
  if o:IsValid() then
    local ok, vp = pcall(function() return o:IsInViewport() end)
    if ok and vp then print(o:GetClass():GetFName():ToString(), "vis="..o:GetVisibility(), o:GetFName():ToString()) end
  end
end
