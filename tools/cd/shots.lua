-- 200 フレームごとに画面を撮る
local m=manager.machine;local n=0
_G.f=emu.add_machine_frame_notifier(function() n=n+1 if n%200==0 then m.screens[":screen"]:snapshot(string.format("S%05d.png",n)) end end)
