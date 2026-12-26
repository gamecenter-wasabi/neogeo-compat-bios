-- ディスクなしで起動し、1500 フレーム目に環境変数 DISC のディスクを入れる。200 フレームごとに撮る。nodisc.sh から使う。
-- 確認する事：入れても MAME が異常終了しない。入れた後のリセットは試さない（本物の BIOS でも MAME 0.276 が異常終了する）
local m=manager.machine;local n=0
_G.f=emu.add_machine_frame_notifier(function() n=n+1
 if n==1500 then print("入れた",m.images[":cdrom"]:load(os.getenv("DISC"))) end
 if n%200==0 then m.screens[":screen"]:snapshot(string.format("S%05d.png",n)) end end)
