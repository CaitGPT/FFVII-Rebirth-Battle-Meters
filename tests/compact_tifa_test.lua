-- The compact style keeps Tifa black, as on the classic panel: her bar is solid black over a 1-px light edge, drawn
-- before it, in the single views and in the grid. Other characters keep their see-through fill and no edge.
package.loaded.compact_view = nil
local View = require("compact_view")

local function snapshot()
    local damage = {average = 100, recent = 100, total = 1000, biggest = 300, attributed = true,
        by_source = {Cloud = 600, Tifa = 400}}
    local empty = {average = 0, recent = 0, total = 0, biggest = 0, by_source = {}}
    return {elapsed = 10, party_order = {"Cloud", "Tifa"},
        kinds = {damage = damage, heal = empty, taken = empty, mp = empty}}
end

local function rects_of(view, color)
    local out = {}
    for i, r in ipairs(view.rects) do if r.color == color then out[#out + 1] = {i = i, r = r} end end
    return out
end

for _, mode in ipairs({"dps_compact", "dps_full", "grid", "stack"}) do
    local view = View.build(snapshot(), mode, {scale = 1}, false)
    assert(view and view.compact, mode .. ": a view")
    local edges = rects_of(view, View.colors.edge)
    assert(#edges == 1, mode .. ": one edge, Tifa's: " .. #edges)
    local black
    for i, r in ipairs(view.rects) do
        if r.color.R == 0 and r.color.G == 0 and r.color.B == 0 and r.color.A == 1 then black = {i = i, r = r} end
    end
    assert(black, mode .. ": Tifa's bar is solid black")
    local e, b = edges[1], black
    assert(e.i < b.i, mode .. ": the edge is drawn first")
    assert(e.r.x == b.r.x - 1 and e.r.y == b.r.y - 1 and e.r.w == b.r.w + 2 and e.r.h == b.r.h + 2,
        mode .. ": the edge is one pixel bigger all round")
end

-- Cloud's fill stays see-through, with no edge.
local view = View.build(snapshot(), "dps_compact", {scale = 1}, false)
local yellow = 0
for _, r in ipairs(view.rects) do
    if r.color.R == 1.00 and r.color.G == 0.85 then
        yellow = yellow + 1
        assert(r.color.A < 1, "Cloud see-through")
    end
end
assert(yellow == 1, "one Cloud bar")
print("compact_tifa ok")
