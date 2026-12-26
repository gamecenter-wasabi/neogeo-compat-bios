-- play.lua の操作をしながら、CD ドライブへの命令（状態を聞く 0 と TOC を聞く 2 を除く）を cdda.txt に記録する。
-- 1 行：フレーム番号、命令（10 個の 4 ビットの値。3 なら 3〜8 個目が開始位置の分・秒・フレーム）、ゲームの MODE
dofile((os.getenv("NEOGEO_CD_TOOLS") or ".").."/play.lua")
local m=manager.machine;local s=m.devices[":maincpu"].spaces["program"];local n=0
local f=io.open("cdda.txt","w");local p={};local last=""
_G.cd_tap=s:install_write_tap(0xff0162,0xff0163,"cdda",function(o,d,k)
  if k&0xff~=0 then p[#p+1]=string.format("%x",d&15)
    if #p==10 then local t=table.concat(p);p={}
      if t:sub(1,1)~="0" and t:sub(1,1)~="2" then f:write(string.format("%d %s %d\n",n,t,s:read_u8(0x10fdaf))) f:flush() end end end end)
-- 1 回の割り込みで 10 個送り終わらなかった時は、途中の物を捨てる
_G.cd_f=emu.add_machine_frame_notifier(function() n=n+1 if n%2==0 and last==#p and #p>0 then p={} end last=#p end)
