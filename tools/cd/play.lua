-- 操作のテスト：タイトル（要求 2）になってから、スタートと A を交互に押し、ゲームが始まる（USER_MODE $10FDAF＝2）かを記録する。
-- 始まった後は、方向と A を押し続ける。画面は、タイトルになってから 150 フレームごとに撮る。
local m=manager.machine;local mem=m.devices[":maincpu"].spaces["program"];local P=m.ioport.ports
local J,S=P[":ctrl1:joy:JOY"].fields,P[":ctrl1:joy:START_SELECT"].fields
local n,z,g=0,nil,nil;local f=io.open("play.txt","w")
local function set(t,k,v) t[k]:set_value(v and 1 or 0) end
_G.s=emu.add_machine_frame_notifier(function() n=n+1
 if not z then if n>60 and mem:read_u8(0x10fdae)==2 then z=n f:write("タイトル "..n.."\n") f:flush() end return end
 local t=n-z;local c=t%120
 if not g and mem:read_u8(0x10fdaf)==2 then g=n f:write("開始 "..n.."\n") f:flush() end
 if t>240 then
  set(S,"P1 Start",c<6 and (not g or n-g<600));set(J,"P1 A",(c>=50 and c<56) or (g and t%20<5));set(J,"P1 Right",g and t%400<200);set(J,"P1 Left",g and t%400>=300) end
 if t%150==0 then m.video:snapshot() end
 if t%600==0 then f:write(string.format("%d MODE=%02X REQ=%02X FD80=%02X\n",t,mem:read_u8(0x10fdaf),mem:read_u8(0x10fdae),mem:read_u8(0x10fd80))) f:flush() end
end)
