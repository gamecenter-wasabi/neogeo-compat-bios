-- 手順を書いて動かすテスト。決まった操作が要る時（ロールプレイングゲームのセーブなど）に使う。カードの命令と答えも card.txt に記録する。
-- 環境変数 STEPS＝「ボタン:押すフレーム数:待つフレーム数:回数」を空白で区切って並べる（回数は省くと 1）。
--   ボタンは A・B・C・D・Up・Down・Left・Right・Start・Select・W（待つだけ）。最後に * を付けると、その手順の終わりで画面を撮る。
-- 環境変数 MASH＝このフレーム番号まで、A の連打とスタートで会話を送る。手順はその後で始まる。
local m=manager.machine;local mem=m.devices[":maincpu"].spaces["program"];local P=m.ioport.ports
local J,S=P[":ctrl1:joy:JOY"].fields,P[":ctrl1:joy:START_SELECT"].fields
local n,M=0,tonumber(os.getenv("MASH") or "0")
local Q={}                                   -- 手順を 1 回ずつに開いた一覧：{ボタン, 押す, 待つ, 撮るか}
for w in (os.getenv("STEPS") or ""):gmatch("%S+") do
 local b,h,r,c=w:match("^(%a+):(%d+):(%d+):?(%d*)");assert(b,"手順の書き方が違います："..w)
 local k=tonumber(c) or 1
 for i=1,k do Q[#Q+1]={b,tonumber(h),tonumber(r),i==k and w:sub(-1)=="*"} end
end
local function press(b,v) local f=J["P1 "..b] or S["P1 "..b];if f then f:set_value(v) end end
local i,t=1,0
_G.s=emu.add_machine_frame_notifier(function() n=n+1
 if n<M then                                 -- 2700 フレームより前は、起動画面とタイトルの前なので押さない
  if n>2700 then press("Start",(n<4000 and n%120<6) and 1 or 0);press("A",n%20<5 and 1 or 0) end return end
 if n==M then press("A",0);press("Start",0) end
 local q=Q[i];if not q then return end
 if t==0 then press(q[1],1) end
 if t==q[2] then press(q[1],0) end
 t=t+1
 if t>=q[2]+q[3] then press(q[1],0);if q[4] then m.video:snapshot() end i=i+1;t=0 end
end)
local f=io.open("card.txt","w")
_G.t2=mem:install_write_tap(0x10fdc6,0x10fdc7,"ans",function(o,d,mk)
 f:write(string.format("%d CMD=%d ANS=%02X SIZE=%X GAME=%04X SUB=%02X PTR=%06X 幅=%04X\n",n,mem:read_u8(0x10fdc4),mk==0xffff and d>>8 or (d&mk)>>8,mem:read_u16(0x10fdcc),mem:read_u16(0x10fdce),mem:read_u8(0x10fdd0),mem:read_u32(0x10fdc8),mk)) f:flush() end)
