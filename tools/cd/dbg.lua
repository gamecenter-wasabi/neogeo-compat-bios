-- 40 フレームごとに、PC と BIOS の変数を記録する。未処理の例外の処理（fault）に入った時は、スタックも書く。
local m=manager.machine;local cpu=m.devices[":maincpu"];local mem=cpu.spaces["program"];local f=io.open("dbg.txt","w");local n=0
local function h(a,l) local s="" for i=0,l-1 do s=s..string.format("%02X",mem:read_u8(a+i)) end return s end
_G.s=emu.add_machine_frame_notifier(function() n=n+1
 if n%40==0 then f:write(string.format("%d PC=%06X SR=%04X SP=%06X err=%s seq=%s pend=%s rx=%s left=%s last=%s dir=%s kind=%s dest=%s au=%s rdy=%s auleft=%s req=%s fd80=%s stk=%s\n",n,cpu.state["CURPC"].value,cpu.state["SR"].value,cpu.state["SP"].value,h(0x10fb50,1),h(0x10fb20,2),h(0x10fb00,2),h(0x10fb0c,10),h(0x10fb2c,2),h(0x10fb38,1),h(0x10fb3a,2),h(0x10feda,2),h(0x10fef4,4),h(0x10fb2f,3),h(0x10f6d9,1),h(0x10f6e0,2),h(0x10fdae,2),h(0x10fd80,4),h(cpu.state["SP"].value&0xffffff,24))) f:flush() end end)
