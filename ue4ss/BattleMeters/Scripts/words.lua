-- The panel's words in the game's text language (game_lang.lua), and display names for the characters. Pure Lua: the
-- game is asked only through the game_lang object main.lua hands to M.use, on the game thread.
--
-- English is shown exactly as written and nothing is fetched for it. Words the game has (character names, Total, Off)
-- come from the game by key in the player's language; `ja` without a key is our own translation ("ours": for a native
-- speaker to check). The English character names stay the internal keys everywhere (colours, order, attribution,
-- meters.json); only what is drawn goes through M.name.
local game_lang = require("game_lang")

local M = {}

M.WORDS = {
    -- Classic panel (meter_view.lua). The titles DPS, HPS and DTPS are the same in every language.
    biggest_hit = {en = "Biggest hit", ja = "最大ダメージ"},               -- ours
    biggest_heal = {en = "Biggest heal", ja = "最大回復量"},               -- ours
    biggest_taken = {en = "Biggest hit taken", ja = "最大被ダメージ"},     -- ours
    last_seconds = {en = "Last {n} seconds", ja = "直近{n}秒"},           -- ours
    total = {en = "Total", key = "$menu_shop_0010_0004", ja = "合計"},     -- the game's (shop total)
    mp_spent = {en = "MP spent", ja = "消費MP"},                           -- ours
    heal_per_mp = {en = "Healing per MP", ja = "MPあたり回復量"},          -- ours
    time = {en = "Time", ja = "戦闘時間"},                                 -- ours
    -- Compact style (compact_view.lua).
    damage = {en = "DAMAGE", ja = "与ダメージ"},                           -- ours (the game's 与ダメージ)
    healing = {en = "HEALING", ja = "回復量"},                             -- ours
    taken = {en = "TAKEN", ja = "被ダメージ"},                             -- ours (the game's 被ダメージ)
    damage_short = {en = "DMG", ja = "与ダメージ"},                        -- ours
    healing_short = {en = "HEAL", ja = "回復量"},                          -- ours
    taken_short = {en = "TAKEN", ja = "被ダメージ"},                       -- ours
    off = {en = "Off", key = "$menu_options_0002_0025", ja = "表示しない"}, -- the game's (Options: Off)
    view_compact = {en = "{meter} · Compact", ja = "{meter}・コンパクト"},  -- ours
    view_full = {en = "{meter} · Full", ja = "{meter}・詳細"},              -- ours
    view_grid = {en = "All · Grid", ja = "全項目（横）"},                    -- ours
    view_stack = {en = "All · Stack", ja = "全項目（縦）"},                  -- ours
    max = {en = "max {n}", ja = "最大{n}"},                                 -- ours
    per_second = {en = "{n}/s", ja = "{n}/秒"},                             -- ours
    fight = {en = "Fight", ja = "戦闘"},                                    -- ours
    per_sec = {en = "Per sec", ja = "毎秒"},                                -- ours
    last_s = {en = "Last {n}s", ja = "直近{n}秒"},                          -- ours
    highest = {en = "Highest", ja = "最大"},                                -- ours
    unattributed = {en = "Unattributed", ja = "内訳不明"},                  -- ours
}

-- Characters by their internal (English) name, in EPlayerType order: the game's names are $menu_partyname_%04d_0000.
M.CHARACTERS = {"Cloud", "Barret", "Tifa", "Aerith", "Red XIII", "Yuffie", "Cait Sith", "Zack", "Sephiroth", "Vincent",
    "Cid"}
local JA_NAMES = {"クラウド", "バレット", "ティファ", "エアリス", "レッドXIII", "ユフィ", "ケット・シー", "ザックス", "セフィロス",
    "ヴィンセント", "シド"} -- the game's own, for when it doesn't answer
local NAME_WORD = {}
for i, name in ipairs(M.CHARACTERS) do
    local word = "name_" .. (i - 1)
    NAME_WORD[name] = word
    M.WORDS[word] = {en = name, key = string.format("$menu_partyname_%04d_0000", i - 1), ja = JA_NAMES[i]}
end
M.UNATTRIBUTED = "Unattributed" -- attribution.lua's key for damage no hit event explained

-- English until main.lua hands over the game-language object (offline tests: English, or a fake game's language).
M.L = game_lang.new({words = M.WORDS, lookup = function() return nil end})
function M.use(L) M.L = L end
function M.english() return M.L:english() end

-- A word by name, values filled in. Call on the game thread.
function M.t(name, values) return M.L:t(name, values) end

-- What to draw for a character key: the game's name in the player's language, "Unattributed" in it; any other name
-- (an actor the mod has no key for) as it is.
function M.name(key)
    if key == M.UNATTRIBUTED then return M.t("unattributed") end
    local word = NAME_WORD[key]
    if word then return M.t(word) end
    return key
end

-- Fitting text into the panel's fixed boxes. Text can't be measured from Lua, so its width is estimated: a UMG font
-- size is in points, drawn at 96 dpi (1 pt = 4/3 px in 1920x1080 units); a full-width character (kana, kanji) is about
-- 1 em, anything else about 0.55 em (Roboto). English is never touched: it draws exactly as it always has.
M.PX_PER_PT, M.WIDE_EM, M.NARROW_EM = 4 / 3, 1.0, 0.55
function M.width(text, size)
    text = tostring(text or "")
    local em = 0
    if utf8.len(text) then
        for _, cp in utf8.codes(text) do em = em + (game_lang.wide(cp) and M.WIDE_EM or M.NARROW_EM) end
    else
        em = #text * M.NARROW_EM
    end
    return em * size * M.PX_PER_PT
end

-- The text cut at a whole character, "…" last, so it fits w at this size. Unchanged when it fits, and in English.
function M.fit(text, w, size)
    if M.english() or type(text) ~= "string" or not size or not w or M.width(text, size) <= w then return text end
    local mark = "…"
    local room = w - M.width(mark, size)
    local out, used = {}, 0
    if not utf8.len(text) then return text end
    for _, cp in utf8.codes(text) do
        local cw = (game_lang.wide(cp) and M.WIDE_EM or M.NARROW_EM) * size * M.PX_PER_PT
        if used + cw > room then break end
        out[#out + 1] = utf8.char(cp)
        used = used + cw
    end
    return table.concat(out) .. mark
end

-- A font size, down to min_ratio of size (whole points), at which the text fits w (the smallest when none does; M.fit
-- then cuts it); size itself when it fits already, and in English.
function M.fit_size(text, w, size, min_ratio)
    if M.english() or type(text) ~= "string" or not size or not w then return size end
    local s = size
    local floor = math.max(6, math.ceil(size * (min_ratio or 0.8)))
    while s > floor and M.width(text, s) > w do s = s - 1 end
    return s
end

return M
