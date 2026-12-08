-- The panel in the game's text language (words.lua, game_lang.lua), with a fake GetString answering as the game would.
-- English must stay exactly as before: tests/compact_view_test.lua and meter_view_test.lua check its words, and this
-- checks that nothing is fetched for it.
local game_lang = require("game_lang")
local words = require("words")
local Compact = require("compact_view")
local Classic = require("meter_view")
local english_default = words.L

local function with_lang(answers, force, fn)
    local asked = {}
    words.use(game_lang.new({words = words.WORDS, force = force,
        lookup = function(key) asked[#asked + 1] = key; return answers[key] end}))
    local ok, err = pcall(fn, asked)
    words.use(english_default)
    if not ok then error(err, 0) end
end
local JA = {
    [game_lang.PROBE] = "はい",
    ["$menu_shop_0010_0004"] = "合計",
    ["$menu_options_0002_0025"] = "表示しない",
    ["$menu_partyname_0000_0000"] = "クラウド", ["$menu_partyname_0001_0000"] = "バレット",
    ["$menu_partyname_0002_0000"] = "ティファ", ["$menu_partyname_0004_0000"] = "レッドXIII",
    ["$menu_partyname_0005_0000"] = "ユフィ", ["$menu_partyname_0006_0000"] = "ケット・シー",
    ["$menu_partyname_0009_0000"] = "ヴィンセント",
}

local function kind(average, recent, total, biggest, by_source, attributed)
    return {average = average, recent = recent, total = total, biggest = biggest, by_source = by_source or {},
        attributed = attributed}
end
local by = {Barret = 51778, ["Red XIII"] = 17074, ["Cait Sith"] = 18248, Unattributed = 900}
local snapshot = {elapsed = 197.9, party_order = {"Barret", "Cait Sith", "Red XIII"}, kinds = {
    damage = kind(440, 976, 87100, 866, by, true), heal = kind(68.7, 0, 13593, 1178, by, true),
    taken = kind(69.7, 0, 13794, 1255, by), mp = kind(0, 0, 40, 12)}}
local config = {rolling_window_seconds = 5, scale = 1}
local function texts(view)
    local out = {}
    for _, t in ipairs(view.texts) do out[t.text] = t end
    return out
end
local function valid_utf8(view)
    for _, t in ipairs(view.texts) do assert(utf8.len(t.text), "broken UTF-8: " .. t.text) end
end

-- English: nothing but the language is asked, and language=en asks nothing.
with_lang({[game_lang.PROBE] = "Yes"}, nil, function(asked)
    local t = texts(Compact.build(snapshot, "grid", config))
    assert(t["Cait Sith"] and t["Barret"] and t["Unattributed"] and t["Total"], "English names and words")
    assert(Compact.view_name("dps_compact") == "DPS · Compact" and Compact.view_name("off") == "Off")
    for _, key in ipairs(asked) do assert(key == game_lang.PROBE, "fetched in English: " .. key) end
    assert(words.fit("A text far too wide for this box", 20, 12) == "A text far too wide for this box", "English uncut")
    assert(words.fit_size("A text far too wide for this box", 20, 12) == 12, "English keeps its size")
end)
with_lang(JA, "en", function(asked)
    assert(Classic.build(snapshot, "hps", config).stats[2][1] == "Total")
    assert(#asked == 0, "language=en: the game isn't asked")
end)

-- Japanese: the game's names and words, ours for the rest; the English names stay the keys.
with_lang(JA, nil, function()
    local hps = Classic.build(snapshot, "hps", config)
    local labels = {}
    for _, s in ipairs(hps.stats) do labels[#labels + 1] = s[1] end
    assert(labels[1] == "直近5秒" and labels[2] == "合計" and labels[3] == "最大回復量" and labels[4] == "消費MP"
        and labels[5] == "MPあたり回復量" and labels[6] == "戦闘時間", table.concat(labels, " | "))
    assert(labels[7] == "バレット" and labels[8] == "レッドXIII" and labels[9] == "ケット・シー" and labels[10] == "内訳不明",
        "characters in the line's order, by the game's names: " .. table.concat(labels, " | "))
    assert(hps.segments[1].name == "Barret" and hps.segments[#hps.segments].name == "Unattributed", "keys unchanged")
    assert(Classic.build(snapshot, "dps", config).stats[3][1] == "最大ダメージ")

    local grid = Compact.build(snapshot, "grid", config)
    valid_utf8(grid)
    local t = texts(grid)
    assert(t["バレット"] and t["レッドXIII"] and t["内訳不明"] and t["合計"] and t["毎秒"] and t["直近5秒"] and t["最大"],
        "grid in Japanese")
    assert(t["与ダメージ"] and t["回復量"] and t["被ダメージ"], "column heads")
    -- Cait Sith's name is wider than the grid's name column at 13 pt: a smaller font, not a cut.
    local cait = t["ケット・シー"]
    assert(cait and cait.size < 13 and cait.size >= 11, "Cait Sith fits by a smaller font: " .. tostring(cait and cait.size))
    -- Colours still follow the keys: the same fills as in English.
    local english = Compact.build(snapshot, "grid", config)
    local function fills(view) local out = {} for _, r in ipairs(view.rects) do out[#out + 1] = r.color end return out end
    local a = fills(grid)
    words.use(english_default); local b = fills(Compact.build(snapshot, "grid", config))
    words.use(game_lang.new({words = words.WORDS, lookup = function(key) return JA[key] end}))
    assert(#a == #b, "same bars"); for i = 1, #a do assert(a[i] == b[i], "bar colour " .. i) end
    assert(english)

    local single = texts(Compact.build(snapshot, "dps_compact", config))
    assert(single["与ダメージ"] and single["440/秒"] and single["最大866"], "compact header")
    local named = texts(Compact.build(snapshot, "hps_full", config, true))
    assert(named["HPS・詳細"], "view name")
    assert(texts(Compact.build(snapshot, "grid", config, true))["全項目（横）"])
    assert(texts(Compact.build(snapshot, "stack", config))["戦闘"])
    assert(texts(Compact.build(snapshot, "off", config, true))["表示しない"], "the game's Off")
    for _, mode in ipairs({"dps_compact", "dps_full", "hps_compact", "hps_full", "dtps_compact", "dtps_full", "grid",
            "stack"}) do
        for _, scale in ipairs({0.8, 1, 1.25}) do
            for _, announce in ipairs({false, true}) do
                local view = Compact.build(snapshot, mode, {rolling_window_seconds = 5, scale = scale}, announce)
                valid_utf8(view)
                for _, x in ipairs(view.texts) do
                    assert(words.width(x.text, x.size) <= x.w + 0.001, mode .. " " .. scale .. ": too wide: " .. x.text)
                end
            end
        end
    end
end)

-- Japanese with a silent game: our own names; an actor with no key keeps its name.
with_lang({[game_lang.PROBE] = "はい"}, nil, function()
    assert(words.name("Vincent") == "ヴィンセント" and words.name("Red XIII") == "レッドXIII")
    assert(words.name("enemy_actor_01") == "enemy_actor_01")
    assert(words.t("total") == "合計" and words.t("off") == "表示しない")
end)

-- Cutting at whole characters: never inside one, "…" last, within the box.
with_lang(JA, nil, function()
    local cut = words.fit("ヴィンセント・ヴァレンタイン", 60, 12)
    assert(utf8.len(cut) and cut:sub(-3) == "…" and words.width(cut, 12) <= 60, cut)
    assert(words.fit("合計", 60, 12) == "合計", "fits: unchanged")
    assert(words.fit_size("ケット・シー", 96, 13) == 12)
end)

-- Every word has English and Japanese, and every character a game key.
for name, w in pairs(words.WORDS) do
    assert(type(w.en) == "string" and w.en ~= "" and type(w.ja) == "string" and w.ja ~= "", name)
end
for i, name in ipairs(words.CHARACTERS) do
    assert(words.WORDS["name_" .. (i - 1)].key == string.format("$menu_partyname_%04d_0000", i - 1), name)
end
print("words_test: ok")
