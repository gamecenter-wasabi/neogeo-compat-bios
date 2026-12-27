-- AES の全部のゲームのテスト：スタートと A ボタンを決まった時刻に押し、2 秒ごとに画面を撮る
local m=manager.machine; local n=0; local P=m.ioport.ports
local st=P[":ctrl1:joy:START_SELECT"].fields["P1 Start"]; local a=P[":ctrl1:joy:JOY"].fields["P1 A"]
_G.f=emu.add_machine_frame_notifier(function()
  n=n+1
  st:set_value(((n>=1200 and n<1208) or (n>=1500 and n<1508) or (n>=1800 and n<1808)) and 1 or 0)   -- 約 20・25・30 秒にスタート
  a:set_value((n>=1560 and n%60<8) and 1 or 0)                                                       -- その後は 1 秒ごとに A
  if n>=300 and n%120==0 then m.screens[":screen"]:snapshot(string.format("f%05d.png",n)) end
end)
