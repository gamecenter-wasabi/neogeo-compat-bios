-- BIOS の機能のテスト（run_tests.py）から、MAME の台本として呼ばれる。
-- 作業フォルダの plan.txt に書かれた操作を、決まったフレームで行い、結果を result.txt に書く。
-- plan.txt の 1 行：基準 フレーム 命令 引数…（空白で区切る）
--   基準：b＝起動から数える、r＝テスト用のプログラムが最初のテストを終えた所（READY）から数える
--   命令：press ポート名の末尾 ビット（16 進） 長さ … ボタンを押す
--         poke 番地 大きさ 値 … メモリーへ書く（番地と値は 16 進）
--         dip ポート名の末尾 ビット（16 進） 値（16 進） … 基板のディップスイッチを切り替える。値＝0 なら入
--         rom 番地 値 … CPU がこの番地（偶数）の 2 バイトを読む時、下のバイトをこの値に見せる（16 進）。カートリッジの見出しを変えて試す時に使う
--         peek 名前 番地 大きさ … メモリーを読んで書き出す
--         jump 番地 … CPU の実行する場所を変える（ふつうの操作では通りにくい入り口を調べる時）
--         silent 回数の番地 時間の番地 1 か 0 … CD のドライブから返事が来ない状態を作る（CD だけ）。返事の回数を増やさず、時間の回数は、書くたびに 200 進める。
--                 時間切れの回数ちょうどの値にはならず、通り過ぎる。0 で元に戻す
--         stall 残りの番地 時間の番地 位置の番地 名前 … 次の CD の読み込みを、1 回だけ途中で止める（CD だけ）。次に欲しいセクターの位置を、ありえない値にして
--                 届いたセクターを受け取らないようにし、時間の回数を 200 進める。時間切れの回数を通り過ぎた形になる。止めたら、名前に 1 を書き出す
--         garble 番地 種類 [回数] … CD のドライブの返事のうち、この種類の物を、別の種類に書き換える（読み取りの失敗を作る。CD だけ）。番地＝返事の先頭。
--                            種類が 0 なら、書き換えをやめる。回数（10 進）を書くと、その数だけ書き換えてやめる
--         lit 名前 … 画面のうち、左上の点と色が違う点の数を書き出す
--         slots … 記録欄を全部書き出す
--         sector 番地 … ここから quit まで、CD の 1 セクターの処理にかかった最大の時間を測り、sector_max に書く（CD だけ）。
--                       始まり＝セクターの割り込みの受け付け（$FF000F へ $20）、終わり＝番地（残りのセクター数）への書き込み
--         keyon … ここから、音の CPU がコインの音（FM のチャンネル 1）を鳴らし始めた回数を数える（MVS だけ）。
--                 SSG-EG の解除（$9D＝0）と、左右の両方から出す設定（$B5＝$C0）を書いた後の、$28＝$F1 だけを数える
--         keys 名前 … 数えた回数を書き出す
--         quit … 予想していない例外の印（crash）と done を書いて終わる
local m = manager.machine
local mem = m.devices[":maincpu"].spaces["program"]
local MAGIC, READY, LOGS, N_LOGS, CRASH = 0x101000, 0x101004, 0x101100, 112, 90   -- cart.s の同じ名前の番地と、記録欄の数、S_CRASH の番号。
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
  dip = function(w) local f = button(w[4], tonumber(w[5], 16)) if f then f.user_value = tonumber(w[6], 16) end end,
  rom = function(w)
    local at, v = tonumber(w[4], 16), tonumber(w[5], 16)
    _G.rom_tap = mem:install_read_tap(at, at + 1, "rom", function(_, data) return data & 0xff00 | v end)
  end,
  peek = function(w) write(w[4], read[w[6]](mem, tonumber(w[5], 16))) end,
  silent = function(w)
    if w[6] == "0" then _G.silent_seq:remove() _G.silent_tick:remove() return end
    local seq, tick = tonumber(w[4], 16), tonumber(w[5], 16)
    local kept, now = mem:read_u16(seq), mem:read_u16(tick)
    _G.silent_seq = mem:install_write_tap(seq, seq + 1, "silent_seq", function() return kept end)
    _G.silent_tick = mem:install_write_tap(tick, tick + 1, "silent_tick", function() now = (now + 200) & 0xffff return now end)
  end,
  stall = function(w)
    local left, tick, want, last, same = tonumber(w[4], 16), tonumber(w[5], 16), tonumber(w[6], 16), 0, nil
    _G.stall = function()                               -- 毎フレーム呼ぶ
      local now = mem:read_u16(left)
      if not same and now >= 3 and now < last then      -- 3 つ以上残っていて、読み込みが進んでいる所で止める
        mem:write_u32(want, 0xffffff00)
        same = 0
      elseif same then
        same = now == last and same + 1 or 0            -- 残りが 3 フレーム変わらなければ、止まっている
        if same == 3 then mem:write_u16(tick, (mem:read_u16(tick) + 200) & 0xffff) _G.stall = nil write(w[7], 1) end
      end
      last = now
    end
  end,
  garble = function(w)
    local at, kind, left = tonumber(w[4], 16), tonumber(w[5], 16), tonumber(w[6] or 1e9)
    if _G.garble_tap then _G.garble_tap:remove() _G.garble_tap = nil end
    if kind == 0 then return end
    _G.garble_tap = mem:install_write_tap(at, at + 1, "garble", function(_, data, mask)
      if mask & 0xff ~= 0 and data & 0xff == kind and left > 0 then left = left - 1 return data & 0xff00 | 0x0e end      -- 下の 8 ビットが種類。$0E は、BIOS が使わない種類
    end)
  end,
  jump = function(w) m.devices[":maincpu"].state["PC"].value = tonumber(w[4], 16) end,
  lit = function(w)
    local s = m.screens[":screen"]
    local base, k = s:pixel(40, 24), 0
    for y = 24, 230, 3 do for x = 40, 330, 3 do if s:pixel(x, y) ~= base then k = k + 1 end end end
    write(w[4], k)
  end,
  sector = function(w)
    local at, start = tonumber(w[4], 16), nil
    _G.longest = 0
    _G.sector_start = mem:install_write_tap(0xff000e, 0xff000f, "sector_start", function(_, data, mask)
      if mask & 0xff ~= 0 and data & 0xff == 0x20 then start = m.time:as_double() end
    end)
    _G.sector_end = mem:install_write_tap(at, at + 1, "sector_end", function()
      if start then _G.longest = math.max(_G.longest, m.time:as_double() - start) start = nil end
    end)
  end,
  keyon = function()
    local reg, set = 0, {}
    _G.keys = 0
    _G.key_tap = m.devices[":audiocpu"].spaces["io"]:install_write_tap(0, 0xffff, "keyon", function(at, data)
      at = at & 0xff                                    -- 上の 8 ビットには、Z80 の B レジスターが出る
      if at == 4 then reg = data                        -- ポート 4＝音源のレジスター番号、5＝値
      elseif at == 5 then
        set[reg] = data
        if reg == 0x28 and data == 0xf1 and set[0x9d] == 0 and set[0xb5] == 0xc0 then _G.keys = _G.keys + 1 end
      end
    end)
  end,
  keys = function(w) write(w[4], _G.keys) end,
  slots = function() for i = 0, N_LOGS - 1 do if i ~= CRASH then write("slot" .. i, mem:read_u32(LOGS + 4 * i)) end end end,   -- CRASH は quit が書く
  quit = function() if _G.longest then write("sector_max", math.floor(_G.longest * 12000000)) end local v = mem:read_u32(LOGS + 4 * CRASH) write("crash", (ready or v == 0xdead) and v or 0) write("done", 1) out:close() m:exit() end,
}
-- 登録した処理がガベージコレクションで消えないように、_G に置く。
_G.selftest = emu.add_machine_frame_notifier(function()
  n = n + 1
  for i = #release, 1, -1 do if n >= release[i][1] then release[i][2]:clear_value() table.remove(release, i) end end
  if not ready and mem:read_u32(MAGIC) == 0x54455354 and mem:read_u16(READY) == 1 then ready = n write("ready_frame", n) end
  if _G.stall then _G.stall() end
  if _G.rom_tap then _G.rom_tap:reinstall() end       -- 本物の BIOS がカートリッジを選び直すと、MAME が番地の割り当てを作り直して監視が外れる
  for _, w in ipairs(plan) do
    local t = w[1] == "b" and n or (ready and n - ready)
    if t == tonumber(w[2]) then act[w[3]](w) end
  end
end)
