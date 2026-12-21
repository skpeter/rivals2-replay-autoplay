local bs = FindFirstOf("WBP_CharacterSelectScreen_C").BP_CssBottomSection
for _,k in ipairs({"BP_PlayerSlot0","BP_PlayerSlot1"}) do
  local b = bs[k].BP_AddCPUButton
  b:OnButtonPressed(0); b:OnButtonReleased(0)
end
print("pressed")
