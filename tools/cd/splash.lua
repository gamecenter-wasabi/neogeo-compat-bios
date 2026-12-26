-- 起動画面を、10 フレームごとに撮る（環境変数 STEP で間隔を替えられる）
local m=manager.machine;local n=0;local s=tonumber(os.getenv("STEP") or "10")
_G.f=emu.add_machine_frame_notifier(function() n=n+1 if n%s==0 then m.screens[":screen"]:snapshot(string.format("S%05d.png",n)) end end)
