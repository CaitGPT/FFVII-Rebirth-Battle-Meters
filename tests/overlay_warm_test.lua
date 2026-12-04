-- The compact panel's widgets are made ahead, a few per call to overlay.warm, collapsed until a view uses them; once
-- warm, the first switch to the grid, the stack or any other view makes no widget on the game thread (the grid's first
-- draw made some forty, over 8 ms, in the game). Runs overlay.lua against fake UMG objects, as overlay_sim_test does.
local saved = {loaded = package.loaded.overlay}
local globals = {"StaticFindObject", "StaticConstructObject", "FName", "FText"}
for _, name in ipairs(globals) do saved[name] = _G[name] end

local made = 0
local function object(kind, fields)
    fields = fields or {}
    fields.kind = kind
    fields.IsValid = function() return true end
    return fields
end
local function widget(kind)
    local w = object(kind, {children = {}})
    function w:SetVisibility(v) self.visibility = v end
    function w:SetColorAndOpacity(c) self.color = c end
    if kind == "CanvasPanel" then
        function w:AddChildToCanvas(child)
            local slot = {child = child}
            function slot:SetAutoSize() end
            function slot:SetPosition(p) self.position = p end
            function slot:SetSize(s) self.size = s end
            self.children[#self.children + 1] = child
            return slot
        end
    elseif kind == "Image" then
        w.Brush = {}
        function w:SetBrushResourceObject(r) self.resource = r end
    elseif kind == "TextBlock" then
        w.Font = {}
        function w:SetShadowOffset() end
        function w:SetShadowColorAndOpacity() end
        function w:SetJustification(j) self.justify = j end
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
local objects = {
    ["/Script/Engine.Default__GameplayStatics"] = object("statics", {GetPlayerController = function() return object("pc") end}),
    ["/Script/UMG.Default__WidgetBlueprintLibrary"] = object("library", {Create = function() return widget("UserWidget") end}),
    ["/Game/Menu/Resident/Texture/U_Status_Base_01.U_Status_Base_01"] = object("texture"),
}
StaticFindObject = function(path) return classes[path] or objects[path] end
StaticConstructObject = function(class)
    if class.makes == "TextBlock" or class.makes == "Image" then made = made + 1 end
    return widget(class.makes)
end
FName = function(s) return s end
FText = function(s) return s end

package.loaded.overlay = nil
local ok, err = pcall(function()
    local overlay = require("overlay")
    local View = require("compact_view")
    local function kind(total, by_source)
        return {average = total / 60, recent = 7, total = total, biggest = 900, by_source = by_source, attributed = true}
    end
    local by = {Cloud = 41200, Tifa = 23050, Barret = 15800, Unattributed = 1200}
    local snapshot = {elapsed = 95, party_order = {"Cloud", "Tifa", "Barret"}, kinds = {
        damage = kind(81250, by), heal = kind(5300, by), taken = kind(9400, by), mp = kind(40, {}),
    }}

    for _, scale in ipairs({1, 0.8, 1.25}) do
        made = 0
        package.loaded.overlay = nil
        overlay = require("overlay")
        local config = {layout = "compact", overlay_x = 48, overlay_y = 240, rolling_window_seconds = 5, scale = scale}
        local capacity = View.capacity(config)
        assert(capacity.rects > 0 and #capacity.texts > 0, "a capacity")

        assert(overlay.warm(capacity, 6) == 0, "nothing to warm before the panel exists")
        overlay.show(View.build(snapshot, "dps_compact", config), config, object("world"))
        local first = made
        local calls, total = 0, 0
        repeat
            local n = overlay.warm(capacity, 6)
            assert(n <= 6, "at most the budget per call")
            total, calls = total + n, calls + 1
            assert(calls < 100, "warming ends")
        until n == 0
        assert(total > 0, "warming made the rest")
        assert(made == first + total)

        -- Every view, plain and just after a key press, now makes nothing.
        local before = made
        for _, mode in ipairs({"grid", "stack", "dps_full", "hps_compact", "hps_full", "dtps_compact", "dtps_full",
                "dps_compact", "off"}) do
            for _, announce in ipairs({true, false}) do
                local view = View.build(snapshot, mode, config, announce)
                if view then overlay.show(view, config, object("world")) end
            end
        end
        assert(made == before, string.format("scale %s: %d widgets made after warming", scale, made - before))
    end
end)

for _, name in ipairs(globals) do _G[name] = saved[name] end
package.loaded.overlay = saved.loaded
if not ok then error(err) end
print("overlay_warm ok")
