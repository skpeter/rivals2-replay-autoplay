local r=_G.FR; r.on=false; local d=r.d; local s=0; local o12,o20,o30=0,0,0
for _,x in ipairs(d) do s=s+x; if x>12.5 then o12=o12+1 end; if x>20 then o20=o20+1 end; if x>30 then o30=o30+1 end end
table.sort(d); local function p(q) return d[math.max(1,math.floor(#d*q))] end
print(string.format("frames %d in %.1fs avg %.2fms p50 %.0f p95 %.0f p99 %.0f max %.0f | >12.5ms %.2f/s  >20ms %.2f/s  >30ms %.2f/s",#d,s/1000,s/#d,p(.5),p(.95),p(.99),d[#d],o12*1000/s,o20*1000/s,o30*1000/s))
local u=FindFirstOf("RivalsUIManagerSubsystem"); print("menu state", u:GetCurrentMenuState(), "world", FindFirstOf("GameViewportClient").World:GetFName():ToString())
