-- ローディング画面を、本物と自作の両方で比べる：play.lua と同じ操作でゲームを始め、LOADFILE の画面の印 $10FDDC＝1 の間、
-- $11C808〜$11C817（描く処理の番地・絵・旗）が変わるたびに load.txt へ書く。画面は play.lua がタイトルの 150 フレームごとに撮る。
local m=manager.machine;local mem=m.devices[":maincpu"].spaces["program"];local n,p=0,""
local f=io.open("load.txt","w")
dofile(os.getenv("NEOGEO_CD_TOOLS").."/play.lua")
_G.lv=emu.add_machine_frame_notifier(function() n=n+1
  local s=string.format("画面=%d 配置=%08X 進み=%08X 絵=%08X 旗=%02X",mem:read_u8(0x10fddc),mem:read_u32(0x11c808),mem:read_u32(0x11c80c),mem:read_u32(0x11c810),mem:read_u8(0x11c817))
  if s~=p and n>900 then p=s f:write(n.." "..s.."\n") f:flush() end
end)
