-- MAME が読み込んだカートリッジの ROM を、Geolith が読む .neo ファイル 1 つに書き出す。
-- 役割と呼ばれる所：make_neo.py が、MAME の -autoboot_script として動かす。
-- 受け取る物：環境変数 NEO_OUT（書き出すファイル）・NEO_NAME（ゲームの名前）。変える物：NEO_OUT のファイルだけ。
-- .neo の形：4096 バイトの見出しの後に、P・S・M・V1・V2・C の順で ROM が並ぶ。

local frames = 0

-- ROM の領域を、from バイト目から終わりまで書く。
-- 16 ビットの値を下のバイトから書く。.neo の P ROM はこの順番で、バイト単位の S・M・V・C ROM は元の並びのままになる
local function put(file, region, from)
  local part = {}
  for at = from, region.size - 8, 8 do                     -- 8 バイトずつ読む（1 バイトずつでは、大きいゲームで 1 分以上かかる）
    part[#part + 1] = ("<I2I2I2I2"):pack(region:read_u16(at), region:read_u16(at + 2), region:read_u16(at + 4), region:read_u16(at + 6))
    if #part == 8192 then file:write(table.concat(part)) part = {} end
  end
  file:write(table.concat(part))
end

NEO_NOTIFIER = emu.add_machine_frame_notifier(function()   -- 変数に入れておかないと、途中で消されて呼ばれなくなる
  frames = frames + 1
  if frames ~= 5 then return end                           -- 暗号を解く処理は起動の時に終わっている。5 フレーム目なら確実
  local found = {}
  for tag, region in pairs(manager.machine.memory.regions) do
    local name = tag:match("cslot1:(.+)$")                 -- 1 つ目のカートリッジの領域だけ
    if name then found[name] = region end
  end
  local p, s, m, c = found["maincpu"], found["fixed"], found["audiocpu"], found["sprites"]
  local v1, v2 = found["ymsnd:adpcma"] or found["ymsnd"], found["ymsnd:adpcmb"]
  if not (p and s and m and v1 and c) then print("領域が足りない") manager.machine:exit() return end
  local skip = m.size > 0x10000 and 0x10000 or 0           -- MAME の音の ROM は、先頭の 64 KB が 2 回入っているので、1 回目を飛ばす
  local ngh = p:read_u16(0x108)                            -- ゲームの番号。Geolith は、これで基板の種類を決める
  local head = "NEO\1" .. string.pack("<I4I4I4I4I4I4I4I4I4I4", p.size, s.size, m.size - skip, v1.size,
    v2 and v2.size or 0, c.size, 0, 0, 0, ngh) .. os.getenv("NEO_NAME"):sub(1, 32)
  local file = assert(io.open(os.getenv("NEO_OUT"), "wb"))
  file:write(head .. ("\0"):rep(4096 - #head))
  put(file, p, 0) put(file, s, 0) put(file, m, skip)
  put(file, v1, 0)
  if v2 then put(file, v2, 0) end
  put(file, c, 0)
  file:close()
  print(string.format("NEO ngh=%04x p=%x s=%x m=%x v1=%x v2=%x c=%x", ngh, p.size, s.size, m.size - skip,
    v1.size, v2 and v2.size or 0, c.size))
  manager.machine:exit()
end)
