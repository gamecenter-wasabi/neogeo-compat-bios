-- 全セットのテスト（regress_mvs.py）から、MAME の台本として呼ばれる。
-- 決まったフレームでコイン・スタート・A ボタンを押し、決まったフレームで画面を保存する。値はどれもこのテストで決めた物。
local m=manager.machine
local ports=m.ioport.ports
local n=0   -- 起動からのフレーム数。基板が再起動した時は 0 に戻る
-- ポートの名前とビットから、ボタンを探す。無ければ nil。
local function button(tag,mask)
  if not ports[tag] then return end
  for _,p in pairs(ports[tag].fields) do if p.mask==mask then return p end end
end
local coin,start,a=button(":AUDIO_COIN",1),button(":edge:joy:START",1),button(":edge:joy:JOY1",16)
local function set(key,on) if key then if on then key:set_value(1) else key:clear_value() end end end
local shots={[300]=1,[700]=1,[1100]=1,[1700]=1,[2300]=1}
-- 変数を _G に置くのは、登録した処理がガベージコレクションで消えないようにするため。
_G.regress_frame=emu.add_machine_frame_notifier(function()
  n=n+1
  set(coin,n>=726 and n<733)                               -- コイン：約 12.3 秒
  set(start,(n>=945 and n<952) or (n>=1150 and n<1157))    -- スタート：約 16 秒と 19.5 秒
  set(a,n>=1300 and n%63<8)                                -- A ボタン：約 1 秒ごとに連打
  if shots[n] then m.screens[":screen"]:snapshot(string.format("f%05d.png",n)) end
end)
