-- config.font: overlay.lua against fake UMG objects. "engine" (the default) makes Roboto TextBlocks as before; "game"
-- makes copies of the game's AllFonts text blocks, given their text as a plain string, and falls back to TextBlocks
-- when the game's blocks can't be found; "auto" uses them only in Japanese. Whether the game draws them is for a live test.
local saved = {loaded = package.loaded.overlay}
local globals = {"StaticFindObject", "StaticConstructObject", "FName", "FText"}
for _, name in ipairs(globals) do saved[name] = _G[name] end
local words = require("words")
local game_lang = require("game_lang")
local english_default = words.L

local function object(kind, fields)
    fields = fields or {}
    fields.kind = kind
    fields.IsValid = function() return true end
    return fields
end
local made = {}
local function widget(kind)
    local w = object(kind, {children = {}})
    made[#made + 1] = w
    function w:SetVisibility(v) self.visibility = v end
    function w:SetColorAndOpacity(c) self.color = c end
    if kind == "CanvasPanel" then
        function w:AddChildToCanvas(child)
            local slot = {}
            function slot:SetAutoSize() end
            function slot:SetPosition() end
            function slot:SetSize() end
            self.children[#self.children + 1] = child
            return slot
        end
    elseif kind == "Image" then
        w.Brush = {}
        function w:SetBrushResourceObject() end
    elseif kind == "TextBlock" or kind == "EndTextBlock" then
        if kind == "TextBlock" then w.Font = {} end
        function w:SetShadowOffset() end
        function w:SetShadowColorAndOpacity() end
        function w:SetJustification() end
        function w:SetText(t) self.text = t end
    elseif kind == "UserWidget" then
        function w:AddToViewport() end
        function w:IsInViewport() return true end
    end
    return w
end
local classes = {}
for _, kind in ipairs({"UserWidget", "TextBlock", "Image", "WidgetTree", "CanvasPanel"}) do
    classes["/Script/UMG." .. kind] = object("class", {makes = kind})
end
local end_text_class = object("class", {makes = "EndTextBlock"})
local templates = {}
for _, tier in ipairs({"Small", "Normal", "Large", "XLarge"}) do
    templates["/Game/Menu/Resident/System/AllFonts.AllFonts_C:WidgetTree." .. tier] =
        object("EndTextBlock", {tier = tier, GetClass = function() return end_text_class end})
end
local with_templates = false
local objects = {
    ["/Script/Engine.Default__GameplayStatics"] = object("statics", {GetPlayerController = function() return object("pc") end}),
    ["/Script/UMG.Default__WidgetBlueprintLibrary"] = object("library", {Create = function() return widget("UserWidget") end}),
    ["/Game/Menu/Resident/Texture/U_Status_Base_01.U_Status_Base_01"] = object("texture"),
}
StaticFindObject = function(path) return classes[path] or objects[path] or (with_templates and templates[path]) or nil end
local copies_of = {}
StaticConstructObject = function(class, outer, name, a, b, c, d, template)
    local w = widget(class.makes)
    if template then copies_of[#copies_of + 1] = template.tier end
    return w
end
FName = function(s) return s end
FText = function(s) return {ftext = s} end

local View = require("compact_view")
local snapshot = {elapsed = 61, party_order = {"Cloud"}, kinds = {
    damage = {average = 10, recent = 1, total = 100, biggest = 9, attributed = true, by_source = {Cloud = 100}}}}
local function texts_made()
    local engine, game = {}, {}
    for _, w in ipairs(made) do
        if w.kind == "TextBlock" and w.text then engine[#engine + 1] = w end
        if w.kind == "EndTextBlock" and w.text then game[#game + 1] = w end
    end
    return engine, game
end
local function draw(font, layout)
    made, copies_of = {}, {}
    package.loaded.overlay = nil
    local overlay = require("overlay")
    local config = {layout = layout or "compact", overlay_x = 48, overlay_y = 240, rolling_window_seconds = 5, font = font}
    local view = layout == "classic" and require("meter_view").build(snapshot, "dps", config)
        or View.build(snapshot, "dps_compact", config)
    overlay.show(view, config, object("world"))
    return texts_made()
end

local ok, err = pcall(function()
    local engine, game = draw(nil)
    assert(#engine > 0 and #game == 0, "default: Roboto TextBlocks")
    assert(type(engine[1].text) == "table" and engine[1].text.ftext, "TextBlocks get an FText")
    with_templates = false
    engine, game = draw("game")
    assert(#engine > 0 and #game == 0, "game font without the game's blocks: Roboto")
    with_templates = true
    engine, game = draw("game")
    assert(#game > 0 and #engine == 0, "game font: copies of the game's blocks")
    assert(type(game[1].text) == "string", "an EndTextBlock takes a plain string")
    assert(copies_of[1] == "Small", "12 pt text from the Small block: " .. tostring(copies_of[1]))
    engine, game = draw("game", "classic")
    assert(#game > 0 and #engine == 0, "the classic panel too")
    engine, game = draw("auto")
    assert(#engine > 0 and #game == 0, "auto in English: Roboto")
    words.use(game_lang.new({words = words.WORDS, lookup = function(key)
        return key == game_lang.PROBE and "はい" or nil end}))
    engine, game = draw("auto")
    assert(#game > 0 and #engine == 0, "auto in Japanese: the game's font")
end)
words.use(english_default)
for _, name in ipairs(globals) do _G[name] = saved[name] end
package.loaded.overlay = saved.loaded
assert(ok, err)
print("overlay_font_test: ok")
