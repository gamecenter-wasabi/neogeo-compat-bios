-- BIOS の機能のテスト（run_tests.py）から、MAME の台本として呼ばれる。
-- 作業フォルダの plan.txt に書かれた操作を、決まったフレームで行い、結果を result.txt に書く。
-- plan.txt の 1 行：基準 フレーム 命令 引数…（空白で区切る）
--   基準：b＝起動から数える、r＝テスト用のプログラムが最初のテストを終えた所（READY）から数える
--   命令：press ポート名の末尾 ビット（16 進） 長さ … ボタンを押す
--         poke 番地 大きさ 値 … メモリーへ書く（番地と値は 16 進）
--         peek 名前 番地 大きさ … メモリーを読んで書き出す
--         lit 名前 … 画面のうち、左上の点と色が違う点の数を書き出す
--         slots … 記録欄を全部書き出す
--         quit … 予想していない例外の印（crash）と done を書いて終わる
local m = manager.machine
local mem = m.devices[":maincpu"].spaces["program"]
local MAGIC, READY, LOGS, N_LOGS, CRASH = 0x101000, 0x101004, 0x101100, 102, 90   -- cart.s の同じ名前の番地と、記録欄の数、S_CRASH の番号。
                                        -- MAGIC も見るのは、CD の BIOS が、ゲームを始める前に同じ番地を自分で使うため
local out = io.open("result.txt", "w")
local function write(name, value) out:write(name, " ", string.format("%x", value), "\n") out:flush() end
local plan = {}
for line in io.lines("plan.txt") do
  local w = {}
  for x in line:gmatch("%S+") do w[#w + 1] = x end
  if #w > 2 then plan[#plan + 1] = w end
end
-- ポート名の末尾（例 joy:JOY1）とビットから、ボタンを探す。見つからない時は、押せないまま進まないように止める。
local function button(tail, mask)
  for tag, port in pairs(m.ioport.ports) do
    if tag:sub(-#tail) == tail then
      for _, f in pairs(port.fields) do if f.mask == mask then return f end end
    end
  end
  write("error_no_button_" .. tail, mask)
  m:exit()
end
local release = {}                                      -- 離すボタンと、そのフレーム
local n, ready = 0, nil                                 -- 起動からのフレーム数と、READY になったフレーム
local read = { ["1"] = mem.read_u8, ["2"] = mem.read_u16, ["4"] = mem.read_u32 }
local put = { ["1"] = mem.write_u8, ["2"] = mem.write_u16, ["4"] = mem.write_u32 }
local act = {
  press = function(w) local f = button(w[4], tonumber(w[5], 16)) if f then f:set_value(1) release[#release + 1] = { n + tonumber(w[6]), f } end end,
  poke = function(w) put[w[5]](mem, tonumber(w[4], 16), tonumber(w[6], 16)) end,
  peek = function(w) write(w[4], read[w[6]](mem, tonumber(w[5], 16))) end,
  lit = function(w)
    local s = m.screens[":screen"]
    local base, k = s:pixel(40, 24), 0
    for y = 24, 230, 3 do for x = 40, 330, 3 do if s:pixel(x, y) ~= base then k = k + 1 end end end
    write(w[4], k)
  end,
  slots = function() for i = 0, N_LOGS - 1 do if i ~= CRASH then write("slot" .. i, mem:read_u32(LOGS + 4 * i)) end end end,   -- CRASH は quit が書く
  quit = function() local v = mem:read_u32(LOGS + 4 * CRASH) write("crash", (ready or v == 0xdead) and v or 0) write("done", 1) out:close() m:exit() end,
}
-- 登録した処理がガベージコレクションで消えないように、_G に置く。
_G.selftest = emu.add_machine_frame_notifier(function()
  n = n + 1
  for i = #release, 1, -1 do if n >= release[i][1] then release[i][2]:clear_value() table.remove(release, i) end end
  if not ready and mem:read_u32(MAGIC) == 0x54455354 and mem:read_u16(READY) == 1 then ready = n write("ready_frame", n) end
  for _, w in ipairs(plan) do
    local t = w[1] == "b" and n or (ready and n - ready)
    if t == tonumber(w[2]) then act[w[3]](w) end
  end
end)
