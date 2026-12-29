-- passive frame recorder; _G.FR restarts on each run
_G.FR = {d={},last=nil,on=true}
if not _G.FR_LOOP then _G.FR_LOOP=true
 LoopInGameThreadAfterFrames(1,function() local r=_G.FR; if not r or not r.on then return end
  local t=os.clock(); if r.last then r.d[#r.d+1]=(t-r.last)*1000 end; r.last=t end) end
print("rec")
