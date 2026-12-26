-- save.lua の操作をしながら、内蔵バックアップ RAM への書き込みを順番どおりに cardw.txt へ記録する（番地 値）。始めの中身は card0.bin
dofile(os.getenv("NEOGEO_CD_TOOLS").."/save.lua")
local s=manager.machine.devices[":maincpu"].spaces["program"];local f=io.open("cardw.txt","w")
local b=io.open("card0.bin","wb") for i=0,8191 do b:write(string.char(s:read_u8(0x800001+i*2))) end b:close()
_G.cw=s:install_write_tap(0x800000,0x803fff,"cardw",function(o,d,k) if k&0xff~=0 then f:write(string.format("%x %x\n",(o&0x3fff)>>1,d&255)) end end)
local c=s
_G.cl=s:install_write_tap(0x10fdc6,0x10fdc7,"cardend",function(o,d,k) f:write("終わり\n") f:flush() end)
