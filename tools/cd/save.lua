-- 保存のテスト：play.lua と同じ操作をしながら、カードの処理に渡された命令と答えを card.txt に記録する。
-- 答え（$10FDC6）は処理の最後に書かれるので、その時に残っている引数（命令・大きさ・ゲームの番号・副番号・データの番地）も読む。
dofile(os.getenv("NEOGEO_CD_TOOLS").."/play.lua")
local m=manager.machine;local mem=m.devices[":maincpu"].spaces["program"]
local f=io.open("card.txt","w");local k=0
_G.t2=mem:install_write_tap(0x10fdc6,0x10fdc7,"ans",function(o,d,mk) k=k+1 if k<600 then
 f:write(string.format("%.2f CMD=%d ANS=%02X SIZE=%X GAME=%04X SUB=%02X PTR=%06X 幅=%04X\n",m.time:as_double(),mem:read_u8(0x10fdc4),mk==0xffff and d>>8 or (d&mk)>>8,mem:read_u16(0x10fdcc),mem:read_u16(0x10fdce),mem:read_u8(0x10fdd0),mem:read_u32(0x10fdc8),mk)) f:flush() end end)
