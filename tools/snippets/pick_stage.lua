for _,b in ipairs(FindAllOf("WBP_StageButton_C") or {}) do
  if b:IsVisible() then pcall(function() b:OnPressedByPlayer(0) end); b:OnReleasedByPlayer(0); print("picked", b:GetFName():ToString()); return end
end
