-- save.lua と同じ操作とテストをしながら、ローディング画面が出るたびに、使った絵の一覧を list.txt に書く（自作の BIOS 用）。
-- 「捨てた」＝$120000 の一覧を正しくないと判定して、BIOS の標準の画面にした物。中身が絵の一覧に見える時は、判定の見落とし。
dofile(os.getenv("NEOGEO_CD_TOOLS").."/save.lua")
local s=manager.machine.devices[":maincpu"].spaces["program"];local n,on=0,0;local f=io.open("list.txt","w")
_G.sl=emu.add_machine_frame_notifier(function() n=n+1
  local v=s:read_u8(0x10fb3d)                    -- LD_ON
  if v==1 and on==0 then
    local r={} for a=0x120000,0x12001e,2 do r[#r+1]=string.format("%04X",s:read_u16(a)) end
    f:write(string.format("%d %s 旗%02X %s\n",n,s:read_u32(0x11c7f8)==0x120000 and "使った" or "捨てた",s:read_u8(0x11c817),table.concat(r," ")));f:flush()
  end
  on=v end)
