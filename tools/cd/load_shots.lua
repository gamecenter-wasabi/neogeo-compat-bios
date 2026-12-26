-- ローディング画面の確認（自作の BIOS 用）：画面が出ている間（$10FB3D＝1）、30 フレームごとに画面を撮り、
-- 出た時刻・消えた時刻・進み具合の最後の値を load.txt に書く。play.lua と同じ操作でゲームも始めるので、途中の読み込みも撮れる。
local m=manager.machine;local mem=m.devices[":maincpu"].spaces["program"];local n,on,k=0,0,0
local f=io.open("load.txt","w")
dofile(os.getenv("NEOGEO_CD_TOOLS").."/play.lua")
_G.ls=emu.add_machine_frame_notifier(function() n=n+1
  local v=mem:read_u8(0x10fb3d)
  if v==1 and on==0 then k=0 f:write(string.format("%d 出た flags=%02X anim=%08X\n",n,mem:read_u8(0x11c817),mem:read_u32(0x11c810))) end
  if v==1 then k=k+1 if k%30==5 then m.screens[":screen"]:snapshot(string.format("D%05d.png",n)) end end
  if v==0 and on==1 then f:write(string.format("%d 消えた 進み%04X\n",n,mem:read_u16(0x10f690))) end
  if v==0 and on==1 then k=-1 end
  if v==0 and k<0 then k=k-1 if k==-8 then m.screens[":screen"]:snapshot(string.format("E%05d.png",n)) end end
  on=v f:flush()
end)
