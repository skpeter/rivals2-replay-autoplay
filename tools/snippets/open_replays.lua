for _, o in ipairs(FindAllOf("MainMenuExtrasTab")) do
  if o:GetFullName():find("Transient") then o:OnReplaysButtonPressed(); print("pressed on", o:GetFullName()) end
end
