-- ローディング画面を本物と並べる動画の材料：フレーム 900〜2099（起動画面の終わり〜タイトルの少し前）を、2 フレームごとに撮る。
-- 本物・自作のどちらの BIOS でも使える（BIOS の RAM は見ない）。ファイル名の数字がフレーム番号。
local m=manager.machine;local n=0
_G.lm=emu.add_machine_frame_notifier(function() n=n+1
  if n>=900 and n<2100 and n%2==0 then m.screens[":screen"]:snapshot(string.format("M%05d.png",n)) end
end)
