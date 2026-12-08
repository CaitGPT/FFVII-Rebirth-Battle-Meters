-- The on-screen meter: plain UMG widgets built at runtime, so the mod needs no Blueprint assets, drawn with the
-- game's own HUD sprites and colours so it sits with the party panels. Text uses the engine's Roboto: the game's
-- EndTextBlock and EndImage draw nothing when created at runtime, and its bitmap fonts only work with them.
-- Draws a plain view table: the classic panel (see meter_view.lua) or a compact layout (see compact_view.lua), which is
-- a list of rectangles and text boxes. Called on the game thread.
--
-- Japanese draws in Roboto too: the engine's Roboto falls back to its DroidSansFallback face for kana and kanji (seen in
-- Simulator Upgrade's panel, 2026-12-03). config.font = "game" (or "auto": only when the panel's language is Japanese)
-- tries the game's own Japanese bitmap font instead: copies of the game's AllFonts text blocks (EndTextBlock), falling
-- back to Roboto for any text that can't be made that way. Untested in the game: "engine" is the default.
local words = require("words")
local M = {}

local WIDTH, PAD = 300, 16
local LABEL = {R = 0.68, G = 0.84, B = 0.95, A = 1}   -- a brighter take on the party panel's "HP" label, for this smaller text
local WHITE = {R = 1, G = 1, B = 1, A = 1}
local DIM = {R = 0.62, G = 0.70, B = 0.76, A = 1}
local SHADOW = {R = 0, G = 0, B = 0, A = 0.6}
local SPRITES = "/Game/Menu/Resident/Texture/"
local VISIBLE, COLLAPSED = 3, 1                       -- ESlateVisibility: HitTestInvisible, Collapsed
local RIGHT = 2                                       -- ETextJustify
local STATS, SECTIONS = 12, 8                         -- HPS: 6 lines, then up to 5 characters and Unattributed
local LINE_HEIGHT = 10
local LINE_EDGE = {R = 0.8, G = 0.92, B = 1, A = 0.7}
local GAUGE_BACK = {R = 0.25, G = 0.33, B = 0.42, A = 1}

local ui = nil

-- The game's font: the AllFonts widget's text blocks, one per size of the game's Japanese system font (bitmap fonts,
-- /Game/Menu/Resident/Font/JP/SystemFont*). A copy made with one as its template keeps its font.
local GAME_FONTS = "/Game/Menu/Resident/System/AllFonts.AllFonts_C:WidgetTree."
local GAME_TIERS = {{up_to = 13, name = "Small"}, {up_to = 18, name = "Normal"}, {up_to = 24, name = "Large"},
    {up_to = math.huge, name = "XLarge"}}
local function log_once(self, key, message)
    self.logged = self.logged or {}
    if self.logged[key] then return end
    self.logged[key] = true
    print("[BattleMeters] overlay: " .. message .. "\n")
end

local function safe(f, ...)
    local ok, value = pcall(f, ...)
    if ok then return value end
    return nil
end
local function valid(object)
    return object ~= nil and safe(function() return object:IsValid() end) == true
end
local function find(path)
    local object = safe(StaticFindObject, path)
    return valid(object) and object or nil
end
local function sprite(name)
    return find(SPRITES .. name .. "." .. name)
end

local function new_name(self, prefix)
    self.count = self.count + 1
    return FName("BattleMeters" .. prefix .. self.count)
end

local function add_image(self, resource, margin, tint, parent)
    local image = StaticConstructObject(self.image_class, self.tree, new_name(self, "Image"))
    if resource then
        image:SetBrushResourceObject(resource)
        image.Brush.DrawAs = 1
        image.Brush.Margin = margin
    end
    image:SetColorAndOpacity(tint or WHITE)
    local slot = (parent or self.canvas):AddChildToCanvas(image)
    slot:SetAutoSize(false)
    return {widget = image, slot = slot}
end

-- A text in the game's font (config.font), or nil: a copy of the AllFonts block nearest in size.
local function add_game_text(self, size, color, justify, parent, shadow, shadow_color)
    local tier = GAME_TIERS[#GAME_TIERS].name
    for _, t in ipairs(GAME_TIERS) do if size <= t.up_to then tier = t.name; break end end
    local template = find(GAME_FONTS .. tier)
    local class = template and safe(function() return template:GetClass() end)
    if not valid(class) then log_once(self, "template", "game font: no " .. GAME_FONTS .. tier .. ", Roboto instead"); return nil end
    local text = safe(StaticConstructObject, class, self.tree, new_name(self, "GameText"), 0, 0, false, false, template)
    if not valid(text) then log_once(self, "copy", "game font: no copy of " .. tier .. ", Roboto instead"); return nil end
    local ok = pcall(function()
        text:SetColorAndOpacity({SpecifiedColor = color, ColorUseRule = 0})
        text:SetShadowOffset(shadow or {X = 2, Y = 1})
        text:SetShadowColorAndOpacity(shadow_color or SHADOW)
        if justify then text:SetJustification(justify) end
    end)
    local slot = ok and safe(function() return (parent or self.canvas):AddChildToCanvas(text) end)
    if not slot then log_once(self, "add", "game font: a copy couldn't be set up, Roboto instead"); return nil end
    slot:SetAutoSize(false)
    log_once(self, "made", "game font in use (first text: " .. tier .. ")")
    return {widget = text, slot = slot, shown = nil, color = color, size = size, game = true}
end

local function add_text(self, size, color, justify, parent, shadow, shadow_color)
    if self.game_font then
        local item = add_game_text(self, size, color, justify, parent, shadow, shadow_color)
        if item then return item end
    end
    local text = StaticConstructObject(self.text_class, self.tree, new_name(self, "Text"))
    text.Font.Size = size
    text.Font.TypefaceFontName = FName("Regular")
    text:SetColorAndOpacity({SpecifiedColor = color, ColorUseRule = 0})
    text:SetShadowOffset(shadow or {X = 2, Y = 1})
    text:SetShadowColorAndOpacity(shadow_color or SHADOW)
    if justify then text:SetJustification(justify) end
    local slot = (parent or self.canvas):AddChildToCanvas(text)
    slot:SetAutoSize(false)
    return {widget = text, slot = slot, shown = nil, color = color, size = size}
end

-- A full-screen canvas inside the panel's. The compact layouts make widgets as they need them, and a canvas draws its
-- children in the order they were added, so bars go on one layer and text on the one above, whatever order they come in.
local function add_layer(self)
    local layer = safe(StaticConstructObject, find("/Script/UMG.CanvasPanel"), self.tree, new_name(self, "Layer"))
    if not valid(layer) then return nil end
    local slot = safe(function() return self.canvas:AddChildToCanvas(layer) end)
    if not slot then return nil end
    slot:SetAutoSize(false)
    slot:SetPosition({X = 0, Y = 0})
    slot:SetSize({X = 4000, Y = 4000})
    return layer
end

local function create(config, world_object)
    local statics = find("/Script/Engine.Default__GameplayStatics")
    local library = find("/Script/UMG.Default__WidgetBlueprintLibrary")
    local widget_class = find("/Script/UMG.UserWidget")
    local text_class, image_class = find("/Script/UMG.TextBlock"), find("/Script/UMG.Image")
    if not (statics and library and widget_class and text_class and image_class) then return nil, "UMG classes not found" end
    local controller = safe(function() return statics:GetPlayerController(world_object, 0) end)
    if not valid(controller) then return nil, "no player controller" end
    local widget = safe(function() return library:Create(controller, widget_class, controller) end)
    if not valid(widget) then return nil, "Create failed" end

    local tree = StaticConstructObject(find("/Script/UMG.WidgetTree"), widget, FName("BattleMetersTree"))
    widget.WidgetTree = tree
    local canvas = StaticConstructObject(find("/Script/UMG.CanvasPanel"), tree, FName("BattleMetersCanvas"))
    tree.RootWidget = canvas
    local self = {widget = widget, tree = tree, canvas = canvas, text_class = text_class, image_class = image_class,
        x = config.overlay_x, y = config.overlay_y, count = 0, rows = {}, sections = {}}
    -- config.font: "engine" (Roboto, the default), "game", or "auto" (the game's font when the panel is in Japanese).
    self.game_font = config.font == "game" or (config.font == "auto" and safe(function() return words.L:japanese() end) == true)

    -- Everything is made up front; what isn't needed is collapsed. Drawn in this order, back to front.
    self.panel = add_image(self, sprite("U_Status_Base_01"), {Left = 0, Top = 0.3, Right = 0, Bottom = 0.3}, {R = 1, G = 1, B = 1, A = 0.95})
    if config.layout ~= "classic" then
        -- Compact: the panel, then a layer of bars and a layer of text, filled as the layouts need them.
        self.compact = true
        self.rect_layer = add_layer(self) or canvas
        self.text_layer = add_layer(self) or canvas
        self.rects, self.text_pools, self.pool_order = {}, {}, {}
        widget:AddToViewport(1000)
        widget:SetVisibility(VISIBLE)
        return self
    end
    self.edge = add_image(self, nil, nil, LINE_EDGE)
    self.back = add_image(self, nil, nil, GAUGE_BACK)
    for i = 1, SECTIONS do self.sections[i] = add_image(self, nil, nil, WHITE) end
    self.title = add_text(self, 22, WHITE)
    self.value = add_text(self, 26, WHITE, RIGHT)
    for i = 1, STATS do
        self.rows[i] = {label = add_text(self, 15, LABEL), value = add_text(self, 17, WHITE, RIGHT)}
    end
    widget:AddToViewport(1000)
    widget:SetVisibility(VISIBLE)
    return self
end

local function place(self, item, x, y, w, h)
    -- Each setter is a reflected call on the game thread, so only touch what changed.
    if item.x ~= x or item.y ~= y then
        item.slot:SetPosition({X = self.x + x, Y = self.y + y})
        item.x, item.y = x, y
    end
    if item.w ~= w or item.h ~= h then
        item.slot:SetSize({X = w, Y = h})
        item.w, item.h = w, h
    end
    if item.hidden ~= false then
        item.widget:SetVisibility(VISIBLE)
        item.hidden = false
    end
end

local function collapse(item)
    if item.hidden ~= true then
        item.widget:SetVisibility(COLLAPSED)
        item.hidden = true
    end
end

local function set_text(self, item, value, x, y, w, h)
    value = words.fit(value, w, item.size) -- not in English: cut to the box at a whole character
    if item.shown ~= value then
        if item.game then item.widget:SetText(value) else item.widget:SetText(FText(value)) end
        item.shown = value
    end
    place(self, item, x, y, w, h)
end

local function set_color(item, color)
    if item.color ~= color then
        item.widget:SetColorAndOpacity(color)
        item.color = color
    end
end

local function draw(self, view)
    local inner = WIDTH - PAD * 2
    local y = 8
    set_text(self, self.title, view.title, PAD, y + 3, inner * 0.4, 32)
    set_text(self, self.value, view.value, PAD + inner * 0.3, y, inner * 0.7, 38)
    y = y + 40
    for i = 1, STATS do
        local stat, pair = view.stats[i], self.rows[i]
        if stat then
            set_text(self, pair.label, stat[1], PAD, y + 2, inner * 0.65, 24)
            set_text(self, pair.value, stat[2], PAD + inner * 0.35, y, inner * 0.65, 24)
            y = y + 24
        else
            collapse(pair.label); collapse(pair.value)
        end
    end
    y = y + 6
    -- The line: the whole party, one section per character. Black has to show on the dark panel, hence the edge.
    if view.show_line then
        place(self, self.edge, PAD - 1, y - 1, inner + 2, LINE_HEIGHT + 2)
        place(self, self.back, PAD, y, inner, LINE_HEIGHT)
    else
        collapse(self.edge); collapse(self.back)
    end
    local x = 0
    for i = 1, SECTIONS do
        local segment, item = view.segments[i], self.sections[i]
        if segment then
            local width = segment.share * inner
            set_color(item, segment.color)
            place(self, item, PAD + x, y, width, LINE_HEIGHT)
            x = x + width
        else
            collapse(item)
        end
    end
    place(self, self.panel, 0, 0, WIDTH, y + (view.show_line and LINE_HEIGHT + 14 or 4))
end

local function set_text_color(item, color)
    if item.color ~= color then
        item.widget:SetColorAndOpacity({SpecifiedColor = color, ColorUseRule = 0})
        item.color = color
    end
end

-- Text widgets are kept per font size and justification, which are set when one is made. Their shadow is darker than
-- the classic panel's, so white text stays readable on the light bars (Cloud's yellow, Cait Sith's white).
local COMPACT_SHADOW, COMPACT_SHADOW_OFFSET = {R = 0, G = 0, B = 0, A = 0.95}, {X = 1.5, Y = 1.5}
local function pool_of(self, size, justify)
    local key = size .. ":" .. justify
    local pool = self.text_pools[key]
    if not pool then
        pool = {items = {}, used = 0}
        self.text_pools[key] = pool
        self.pool_order[#self.pool_order + 1] = pool
    end
    return pool
end

local function new_text(self, size, justify)
    return add_text(self, size, WHITE, justify ~= 0 and justify or nil, self.text_layer, COMPACT_SHADOW_OFFSET,
        COMPACT_SHADOW)
end

local function pooled_text(self, size, justify)
    local pool = pool_of(self, size, justify)
    pool.used = pool.used + 1
    local item = pool.items[pool.used]
    if not item then
        item = new_text(self, size, justify)
        pool.items[pool.used] = item
    end
    return item
end

-- A compact layout: the panel sized to it, then its rectangles and text, reusing widgets from the last draw.
local function draw_compact(self, view)
    place(self, self.panel, 0, 0, view.width, view.height)
    for i, r in ipairs(view.rects) do
        local item = self.rects[i]
        if not item then
            item = add_image(self, nil, nil, WHITE, self.rect_layer)
            self.rects[i] = item
        end
        set_color(item, r.color)
        place(self, item, r.x, r.y, r.w, r.h)
    end
    for i = #view.rects + 1, #self.rects do collapse(self.rects[i]) end
    for _, pool in ipairs(self.pool_order) do pool.used = 0 end
    for _, t in ipairs(view.texts) do
        local item = pooled_text(self, t.size, t.justify)
        set_text_color(item, t.color)
        set_text(self, item, t.text, t.x, t.y, t.w, t.h)
    end
    for _, pool in ipairs(self.pool_order) do
        for i = pool.used + 1, #pool.items do collapse(pool.items[i]) end
    end
end

function M.show(view, config, world_object)
    -- A level change takes the panel off the screen without destroying it.
    if not (ui and valid(ui.widget) and safe(function() return ui.widget:IsInViewport() end) == true) then
        local made, problem = create(config, world_object)
        if not made then
            if M.last_error ~= problem then print("[BattleMeters] overlay: " .. tostring(problem) .. "\n") end
            M.last_error = problem
            return
        end
        ui = made
        print("[BattleMeters] overlay created\n")
    end
    if ui.hidden then
        ui.widget:SetVisibility(VISIBLE)
        ui.hidden = false
    end
    if view.compact and ui.compact then
        draw_compact(ui, view)
    elseif not view.compact and not ui.compact then
        draw(ui, view)
    end
end

-- Makes up to budget of the compact panel's widgets ahead (capacity: compact_view.capacity), collapsed until a view
-- uses them, so switching to a bigger view doesn't make them all at once: the grid's first draw made some forty, over
-- 8 ms on the game thread. Returns how many it made: 0 once everything is made (a new panel, after a level change,
-- starts again), or with no compact panel yet.
function M.warm(capacity, budget)
    local self = ui
    if not (self and self.compact and capacity) or self.warmed then return 0 end
    local made = 0
    while made < budget and #self.rects < capacity.rects do
        local item = add_image(self, nil, nil, WHITE, self.rect_layer)
        collapse(item)
        self.rects[#self.rects + 1] = item
        made = made + 1
    end
    for _, need in ipairs(capacity.texts) do
        local pool = pool_of(self, need.size, need.justify)
        while made < budget and #pool.items < need.count do
            local item = new_text(self, need.size, need.justify)
            collapse(item)
            pool.items[#pool.items + 1] = item
            made = made + 1
        end
    end
    if made < budget then self.warmed = true end
    return made
end

function M.hide()
    if ui and not ui.hidden and valid(ui.widget) then
        ui.widget:SetVisibility(COLLAPSED)
        ui.hidden = true
    end
end

return M
