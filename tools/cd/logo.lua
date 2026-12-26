-- ローディング画面を調べる台本：ディスクの LOGO_x.PRG が読まれた後の $120000〜$1257FF を logo.bin に書き、
-- 読み込みの間（フレーム 930〜）の画面を 60 フレームごとに撮る。本物・自作のどちらの BIOS でも使える。
local m=manager.machine;local n=0
_G.f=emu.add_machine_frame_notifier(function()
  n=n+1
  if n>=930 and n%60==0 then m.screens[":screen"]:snapshot(string.format("L%05d.png",n)) end
  if n==1100 then
    local s=m.devices[":maincpu"].spaces["program"];local t={}
    for a=0x120000,0x1257fe,2 do local v=s:read_u16(a);t[#t+1]=string.char(v>>8,v&255) end
    local f=io.open("logo.bin","wb");f:write(table.concat(t));f:close()
    f=io.open("info.txt","w")
    local k={} for a=0x130000,0x130009 do k[#k+1]=string.format("%02X",s:read_u8(a)) end
    local c=0 for a=0x111a06,0x1159e6,32 do if s:read_u8(a)~=0 then c=c+1 end end   -- 本物の BIOS のファイルの一覧（最大 512 件）
    f:write(string.format("sys=%s files=%d flag=%d anim=%08X st=%02X\n",table.concat(k),c,s:read_u8(0x10fddc),s:read_u32(0x11c810),s:read_u8(0x11c817)));f:close()
  end
end)
