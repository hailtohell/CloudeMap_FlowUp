-- CloudeMap_FlowUp | FlowUp Forever's guide targets on CloudeMap, with the way to them.
--
-- FlowUp keeps its targets private (its addon namespace) and has no public API. What it does show
-- is its own minimap pins: frames on the Minimap whose field `sp` holds the spot they mark, and
-- `sp.s` the guide step itself (its targets `g`, area radius `r`). Those fields are read here, never
-- written; nothing of FlowUp's or Blizzard's is hooked, replaced or moved. A tooltip is FlowUp's
-- own: its pin's OnEnter, with the tooltip moved onto our pin (as CloudeMap does for HereBeDragons).
--
-- FlowUp's minimap pins exist only for targets on the player's continent. Further away, the last
-- step read is kept until FlowUp shows another one.

local _, ns = ...

local CAT = "flowup"                    -- the targets' pins
local CAT_AREA = "flowupareas"          -- their areas (no pins: a switch in CloudeMap's Pins list)
local CAT_PATH = "flowuppath"           -- the way to them (likewise)
local MEDIA = "Interface\\AddOns\\FlowUp\\Media\\"        -- (its GPL textures: circle for the areas)
local GFX = "Interface\\AddOns\\CloudeMap_FlowUp\\Gfx\\"
local OWN_PIN = GFX .. "Pin_C"          -- a plain target ("o"), when FlowUp's pin tells nothing more
-- FlowUp's logo is All Rights Reserved and "may only be shown as part of FlowUp": never shown here
local ACCENT = { 0, 0.69, 0.81 }        -- FlowUp's default accent (its areas)
local WAY = { 0.1, 0.45, 1 }            -- FlowUp's way: bluer, told from Shortest Path's own journey (gold by default)
local BLUE, TINT = { 0.1, 0.35, 1 }, 0.35   -- the way's other legs: Shortest Path's colour for each, this much bluer
local TOUCH = 5                         -- screen pixels between our line and the journey's where they are the same:
                                        -- both are 2.5 wide with 5-pixel outlines, so the outlines touch (dots: their 9-pixel rims)
local SHARED = 3                        -- screen pixels: this close to the journey's walk under way, running the same way, is shared
local MATCH = 1.5                       -- canvas units: a leg of ours ending this near a journey leg's ends is that leg
local MIN_PIN = 16
local SEGS = 48                         -- segments of an area's outline
local AREA_A, RING_A = 0.13, 0.8
local LATER_A = 0.45                    -- the legs between the other targets recede
local STEP = 4                          -- screen pixels between the points of a drawn walk
local MAX_LINES = 1500
local HERO_EVERY = 0.2                  -- while CloudeMap is shown: how often the hero's end is checked
local CUT_STEP = 10                     -- walk points the hero passes before the walked part is cut off (a rebuild)
local CONNECT = 0.8                     -- canvas units (about 9 yards): further than this off the walk, a line joins the hero to it
local MOVED = 2                         -- screen pixels the hero moves before the line follows
local READ_MOVED = 2.5                  -- canvas units the hero walks (about 30 yards) before FlowUp is read again
local READ_GAP = 1                      -- and never more often than this (seconds)
local sqrt, max, cos, sin, pi, floor = math.sqrt, math.max, math.cos, math.sin, math.pi, math.floor

local st = { spots = {}, polys = {}, discs = {}, lines = {}, shown = 0, nDisc = 0, src = "none", reads = 0 }
ns.state = st

local function Secret(v) return issecretvalue and issecretvalue(v) or false end
local function Num(v) if not Secret(v) and type(v) == "number" and v == v then return v end end
local function True(v) return not Secret(v) and v == true end
local function CM() return rawget(_G, "CloudeMap") end
local function Map() local cm = CM(); return cm and cm.Map end
local function On(id) local cm = CM(); return cm and cm.IsEnabled and cm.IsEnabled(id) end
local function Now() return GetTime and GetTime() or 0 end

local function FlowUpDB()
    local db = rawget(_G, "FlowUpDB")
    return type(db) == "table" and db or nil
end
-- FlowUp's own map pin is switched off: it sets the game's waypoint instead (CloudeMap draws that)
local function OwnPinOff()
    local db = FlowUpDB()
    return db and type(db.opts) == "table" and db.opts.mapPin == false or false
end

---------------------------------------------------------------------------
-- Reading FlowUp's minimap pins
---------------------------------------------------------------------------
local function IsPin(f)
    if type(f) ~= "table" then return false end
    local sp = rawget(f, "sp")
    return type(sp) == "table" and type(sp.s) == "table" and rawget(f, "ring") ~= nil
        and rawget(f, "glyph") ~= nil and rawget(f, "icon") ~= nil
end
-- every FlowUp pin on the Minimap (shown or not: a hidden one keeps the spot it last showed)
local function AllPins()
    local mm = rawget(_G, "Minimap")
    local out = {}
    if type(mm) ~= "table" or type(mm.GetChildren) ~= "function" then return out end
    local kids = { mm:GetChildren() }
    for i = 1, #kids do
        if IsPin(kids[i]) then out[#out + 1] = kids[i] end
    end
    return out
end
local function Shown(f)
    local ok, v = pcall(f.IsShown, f)
    return ok and True(v)
end

-- a group target FlowUp would drop: its quest handed in or complete, or its objective done
-- (FlowUp's own test is private; this is the public part of it)
local function Done(tg)
    local q = tonumber(tg.q)
    local QL = rawget(_G, "C_QuestLog")
    if not (q and type(QL) == "table") then return false end
    if QL.IsQuestFlaggedCompleted then
        local ok, v = pcall(QL.IsQuestFlaggedCompleted, q)
        if ok and True(v) then return true end
    end
    if QL.IsComplete then
        local ok, v = pcall(QL.IsComplete, q)
        if ok and True(v) then return true end
    end
    local i = tonumber(tg.i)
    if i and QL.GetQuestObjectives then
        local ok, objs = pcall(QL.GetQuestObjectives, q)
        local o = ok and type(objs) == "table" and objs[i]
        if type(o) == "table" and True(o.finished) then return true end
    end
    return false
end

-- the spots of a step, as FlowUp's MapPin.Spots makes them (x, y in 0..100)
local function StepSpots(s, live)
    local out, seen = {}, {}
    if type(s.g) == "table" then
        for _, tg in ipairs(s.g) do
            if type(tg) == "table" then
                local m, x, y = Num(tg.m), Num(tg.x), Num(tg.y)
                if m and x and y and (live[tg] or not Done(tg)) then
                    local k = m .. ":" .. x .. ":" .. y
                    if not seen[k] then
                        seen[k] = true
                        out[#out + 1] = { s = s, tg = tg, m = m, x = x, y = y, r = Num(tg.r) }
                    end
                end
            end
        end
        if #out > 0 then return out end
    end
    local m, x, y = Num(s.m), Num(s.x), Num(s.y)
    if m and x and y then out[1] = { s = s, m = m, x = x, y = y, r = Num(s.r) or Num(s.roam) } end
    return out
end

local function ContinentOf(m)
    local T = Enum and Enum.UIMapType and Enum.UIMapType.Continent or 2
    for _ = 1, 8 do
        if not m or m == 0 or not C_Map.GetMapInfo then return end
        local info = C_Map.GetMapInfo(m)
        if type(info) ~= "table" then return end
        if info.mapType == T then return m end
        m = info.parentMapID
    end
end
local function HeroContinent()
    if not C_Map.GetBestMapForUnit then return end
    local ok, m = pcall(C_Map.GetBestMapForUnit, "player")
    if ok and Num(m) then return ContinentOf(m) end
end
local function InInstance()
    if not IsInInstance then return false end
    local ok, v = pcall(IsInInstance)
    return ok and True(v)
end

-- Our pins look like FlowUp's own: its circle and ring with the step's glyph or icon in the middle,
-- drawn ahead of time into Gfx\\Pin_*.tga (tools/make_pins.py). The choice is FlowUp's own
-- (UI.lua SetIcon, as MapPin.lua's Paint calls it): a group target is { t = "C", o = its kind };
-- a step's own kind (kill, loot, group, fork) gets its icon, else the game atlas for its event or
-- type (a quest, a hand-in, a dungeon: drawn with their glyph; a flight master or innkeeper: the
-- atlas itself), else the glyph of its type. A /way waypoint has no type: FlowUp shows its logo
-- there, which is never shown here, so it gets the plain "o".
local GLYPH_PIN = { C = true, A = true, T = true, K = true, V = true, S = true, N = true, D = true }
local STEP_PIN = { kill = true, loot = true, group = true, fork = true }
local ATLAS_T = { A = "A", T = "T", D = "D" }
local ATLAS_EV = { taxi = "FlightMaster", bind = "Innkeeper", hearth = "Innkeeper" }
local function OwnPin(key) return { texture = GFX .. "Pin_" .. key } end
local function SpotIcon(sp)
    local s = sp.s
    local t, o, ev
    if sp.tg then t, o = "C", sp.tg.o else t, o, ev = s.t, s.o, s.ev end
    if type(o) == "string" and STEP_PIN[o] then return OwnPin(o) end
    if type(ev) == "string" and ATLAS_EV[ev] then return { atlas = ATLAS_EV[ev] } end
    if type(t) == "string" and ATLAS_T[t] then return OwnPin(ATLAS_T[t]) end
    if type(t) == "string" and GLYPH_PIN[t] then return OwnPin(t) end
    return OwnPin("C")
end

---------------------------------------------------------------------------
-- Tooltips: FlowUp's own, from a pin of its that shows the same step
---------------------------------------------------------------------------
local function SourceFor(spot)
    local any
    for _, f in ipairs(AllPins()) do
        local sp = rawget(f, "sp")
        if sp.s == spot.s then
            if spot.tg and sp.tg == spot.tg then return f end
            any = any or f
        end
    end
    return any
end
-- Below FlowUp's own tooltip, the route to this target when there is one, worded as
-- CloudeMap_ShortestPath words a journey's goal: "Route" and its time, then the steps (the
-- first in white)
local function RouteTip(tt, spot)
    local w = st.walks and st.walks.walk
    if not (w and w.planned and w.key == spot.m .. ":" .. spot.x .. ":" .. spot.y) then return end
    local steps = {}
    for _, part in ipairs(w.parts) do
        if part.text and #steps < 12 then steps[#steps + 1] = part.text end
    end
    if #steps == 0 then return end
    local secs = w.seconds
    local left = secs and (SecondsToTime and SecondsToTime(secs) or (floor(secs) .. " s")) or nil
    tt:AddLine(" ")
    if left then tt:AddDoubleLine("Route", left, 1, 1, 1, 1, 1, 1) else tt:AddLine("Route", 1, 1, 1) end
    for i, text in ipairs(steps) do
        if i == 1 then tt:AddLine(text, 1, 1, 1, true) else tt:AddLine(text, 1, 0.82, 0, true) end
    end
    tt:Show()
end

local function Enter(btn, pin)
    local tt = GameTooltip
    if not tt then return end
    local f = SourceFor(pin.spot)
    local fn = f and f.GetScript and f:GetScript("OnEnter")
    st.entered = nil
    if fn and pcall(fn, f) then
        st.entered = f
        if tt.GetOwner and tt:GetOwner() == f and tt:IsShown() then
            pcall(function()
                tt:ClearAllPoints()
                tt:SetPoint("BOTTOMLEFT", btn, "TOPRIGHT", 2, 2)
            end)
            pcall(RouteTip, tt, pin.spot)
        end
        return
    end
    local s = pin.spot.s
    tt:SetOwner(btn, "ANCHOR_RIGHT")
    tt:AddLine("FlowUp", ACCENT[1], ACCENT[2], ACCENT[3])
    local text = not Secret(s.plain) and type(s.plain) == "string" and s.plain or "Guide target"
    tt:AddLine(text, 1, 1, 1, true)
    tt:Show()
    pcall(RouteTip, tt, pin.spot)
end
local function Leave()
    local f = st.entered
    st.entered = nil
    local fn = f and f.GetScript and f:GetScript("OnLeave")
    if fn then pcall(fn, f) elseif GameTooltip then GameTooltip:Hide() end
end

-- A /way waypoint (FlowUp 1.2.22+, `s.way`): right-click removes it through FlowUp's own public
-- slash command, `/fway clear` (Andy's choice, 2026-11-27). A read follows, as FlowUp clears it.
local Later
local function Click(pin, button)
    local s = pin.spot and pin.spot.s
    if button ~= "RightButton" or not (s and s.way == true) then return end
    local cmd = type(SlashCmdList) == "table" and rawget(SlashCmdList, "FLOWUPWAY")
    if type(cmd) ~= "function" then return end
    Leave()
    pcall(cmd, "clear")
    if Later then Later() end
end

---------------------------------------------------------------------------
-- Shapes in canvas units: each area's ring and disc, the way from the hero to the nearest
-- target, and on through the others
---------------------------------------------------------------------------
local yards = {}            -- per map: canvas units per yard across and down
local function WorldXY(m, x, y)
    if not (C_Map.GetWorldPosFromMapPos and CreateVector2D) then return end
    local ok, _, pos = pcall(C_Map.GetWorldPosFromMapPos, m, CreateVector2D(x, y))
    if not (ok and type(pos) == "table") then return end
    local a, b = pos.x, pos.y
    if (a == nil or b == nil) and pos.GetXY then a, b = pos:GetXY() end
    if Num(a) and Num(b) then return a, b end
end
local function Yards(m)
    local c = yards[m]
    if c ~= nil then return c end
    c = false
    local M = Map()
    local cx0, cy0 = M.ToCanvas(m, 0, 0)
    local cx1, cy1 = M.ToCanvas(m, 1, 1)
    if not (cx0 and cx1) then yards[m] = c return c end
    local across, down
    if C_Map.GetMapWorldSize then
        local ok, w, h = pcall(C_Map.GetMapWorldSize, m)
        if ok then across, down = Num(w), Num(h) end
    end
    if not (across and down and across > 0 and down > 0) then
        -- the map's x runs along the world's y and its y along the world's x
        local a0, b0 = WorldXY(m, 0, 0)
        local a1, b1 = WorldXY(m, 1, 1)
        if a0 and a1 then across, down = math.abs(b1 - b0), math.abs(a1 - a0) end
    end
    if across and down and across > 0 and down > 0 then c = { (cx1 - cx0) / across, (cy1 - cy0) / down } end
    yards[m] = c
    return c
end

local function Poly(alpha, width)
    local p = { a = alpha, w = width }
    st.polys[#st.polys + 1] = p
    return p
end

---------------------------------------------------------------------------
-- Walks: Shortest Path Forever's public walking search (API.WalkPath, API 2.7+), over its own nav
-- data and under its own frame budget. It starts no journey and keeps its requests by owner, so it
-- never touches a journey of Shortest Path's own. Without it (not installed, in combat, no nav data
-- for the place, another continent) the way is a straight line.
---------------------------------------------------------------------------
local OWNER, LEG_OWNER = "CloudeMap_FlowUp", "CloudeMap_FlowUp legs"
local ASK_GAP = 2           -- seconds between two asks for the hero's walk
local RETRY = 10            -- after a failed ask for a target, before asking again
local OFF = 2               -- canvas units (about 23 yards) off the walk before a new one is asked for
local AHEAD = 40            -- walk points looked at ahead of the hero's progress
local MAX_LEGS = 8          -- walks between the other targets, at most
local W = { askedAt = -1e9, legs = {}, legQ = {} }
st.walks = W

local function SPF()
    local t = rawget(_G, "ShortestPathForever")
    local api = type(t) == "table" and rawget(t, "API")
    if type(api) == "table" and type(api.WalkPath) == "function" then return api end
end
local function Key(sp) return sp.m .. ":" .. sp.x .. ":" .. sp.y end
local function Place(sp) return { map = sp.m, x = sp.x / 100, y = sp.y / 100 } end
local function HerePlace()
    if not (C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local ok, m = pcall(C_Map.GetBestMapForUnit, "player")
    if not (ok and Num(m)) then return end
    local ok2, pos = pcall(C_Map.GetPlayerMapPosition, m, "player")
    if not (ok2 and type(pos) == "table") then return end
    local x, y = pos.x, pos.y
    if (x == nil or y == nil) and pos.GetXY then x, y = pos:GetXY() end
    if Num(x) and Num(y) then return { map = m, x = x, y = y } end
end
-- The map a point really lies on: Shortest Path names a walk's points on the zone (Dun Morogh),
-- while CloudeMap draws a city with its own map (Ironforge) bigger, on top, and places the hero
-- there. A point in such a city is moved onto the city's map, as the hero is. Maps CloudeMap does
-- not draw (caves) are lifted back up by its ToCanvas.
local function Deepest(m, x, y)
    if not (C_Map.GetMapInfoAtPosition and C_Map.GetMapRectOnMap) then return m, x, y end
    for _ = 1, 3 do
        local ok, info = pcall(C_Map.GetMapInfoAtPosition, m, x, y)
        local c = ok and type(info) == "table" and Num(info.mapID)
        if not c or c == m then break end
        local ok2, l, r, t, b = pcall(C_Map.GetMapRectOnMap, c, m)
        if not (ok2 and Num(l) and Num(r) and Num(t) and Num(b)) or r <= l or b <= t then break end
        local cx, cy = (x - l) / (r - l), (y - t) / (b - t)
        if cx < 0 or cx > 1 or cy < 0 or cy > 1 then break end
        m, x, y = c, cx, cy
    end
    return m, x, y
end
-- a target where CloudeMap draws it (map, x, y in 0..1), worked out once per spot
local function Where(sp)
    if not sp.dm then sp.dm, sp.dx, sp.dy = Deepest(sp.m, sp.x / 100, sp.y / 100) end
    return sp.dm, sp.dx, sp.dy
end
-- a walk's waypoints on the canvas, as one flat list x1, y1, x2, y2 ...
local function Canvas(path)
    local M = Map()
    local pts = {}
    if type(path) ~= "table" or type(path.waypoints) ~= "table" then return end
    for _, w in ipairs(path.waypoints) do
        if type(w) == "table" and Num(w.map) and Num(w.x) and Num(w.y) then
            local cx, cy = M.ToCanvas(Deepest(w.map, w.x, w.y))
            if cx then pts[#pts + 1] = cx; pts[#pts + 1] = cy end
        end
    end
    if #pts >= 4 then return pts end
end

local Refresh               -- (after a walk comes back: shapes and drawing again)
-- The journey Shortest Path is guiding (whoever owns it), placed as CloudeMap_ShortestPath places
-- it (plain ToCanvas): each leg's kind and ends, to find ours that are the same leg, and the walk
-- under way along Guidance's bends, to find where our walk runs along it. Read, never changed.
local function JourneyNow()
    local api = SPF()
    if not (api and type(api.Journey) == "function") then return nil end
    local okJ, j = pcall(api.Journey)
    if not (okJ and type(j) == "table" and type(j.legs) == "table") then return nil end
    local M = Map()
    local out = { legs = {} }
    local function XY(pl)
        if type(pl) == "table" and Num(pl.map) and Num(pl.x) and Num(pl.y) then return M.ToCanvas(pl.map, pl.x, pl.y) end
    end
    for i, leg in ipairs(j.legs) do
        if type(leg) == "table" then
            local fx, fy = XY(leg.from)
            local tx, ty = XY(leg.to)
            if fx and tx then out.legs[#out.legs + 1] = { mode = leg.mode, fx = fx, fy = fy, tx = tx, ty = ty, first = i == 1 } end
        end
    end
    local first = j.legs[1]
    if type(first) == "table" and first.mode == "walk" and type(api.Guidance) == "function" then
        local okG, g = pcall(api.Guidance)
        local w = okG and type(g) == "table" and type(g.waypoints) == "table" and g.waypoints
        if w and #w > 0 then
            local line = {}
            for k = math.max(1, (tonumber(g.index) or 1) - 1), #w do
                local x, y = XY(w[k])
                if x then line[#line + 1] = x; line[#line + 1] = y end
            end
            if #line >= 4 then out.guide = line end
        end
    end
    return out
end

-- A planned route's place on the canvas (cities drawn bigger: see Deepest)
local function PlaceXY(pl)
    if type(pl) ~= "table" or not (Num(pl.map) and Num(pl.x) and Num(pl.y)) then return end
    return Map().ToCanvas(Deepest(pl.map, pl.x, pl.y))
end

-- A PlanRoute answer as parts to draw, as CloudeMap_ShortestPath draws a journey: a walk as
-- breadcrumb dots along its bends, a flight along its flight paths, a boat or zeppelin along the
-- ship's path (Paths.lua), every other leg straight; each in Shortest Path's colour for its kind,
-- tinted blue.
-- (tinted towards blue, as all of FlowUp's way is, to tell it from Shortest Path's own journey)
local LEG_COLOR = {
    flight = { 0.2, 1, 0.35 }, boat = { 0, 0.75, 1 }, zeppelin = { 1, 0.35, 0.1 },
    lift = { 1, 0.5, 0.25 }, tram = { 1, 0.5, 0.25 },                       -- ORANGE_FONT_COLOR
    portal = { 0.85, 0.35, 1 }, passage = { 0.85, 0.35, 1 }, teleport = { 0.85, 0.35, 1 },
}
for _, c in pairs(LEG_COLOR) do
    for i = 1, 3 do c[i] = c[i] * (1 - TINT) + BLUE[i] * TINT end
end
local function Parts(route)
    if type(route) ~= "table" or type(route.legs) ~= "table" then return end
    local M = Map()
    local parts = {}
    for _, leg in ipairs(route.legs) do
        if type(leg) == "table" then
            local part = { mode = leg.mode, text = type(leg.text) == "string" and leg.text or nil,
                seconds = Num(leg.seconds), polys = {} }
            -- its ends as CloudeMap_ShortestPath places a journey's, to match the journey's legs
            if type(leg.from) == "table" and type(leg.to) == "table" and Num(leg.from.map) and Num(leg.to.map) then
                part.fx, part.fy = M.ToCanvas(leg.from.map, leg.from.x, leg.from.y)
                part.tx, part.ty = M.ToCanvas(leg.to.map, leg.to.x, leg.to.y)
            end
            local straight
            local ax, ay = PlaceXY(leg.from)
            local bx, by = PlaceXY(leg.to)
            if ax and bx then straight = { ax, ay, bx, by } end
            if leg.mode == "walk" then
                part.dots = true
                part.polys[1] = Canvas({ waypoints = leg.waypoints }) or straight
            else
                part.color = LEG_COLOR[leg.mode] or WAY
                local ship = ns.ShipPath and ns.ShipPath(leg)
                if ship then
                    part.polys = ship
                else
                    part.polys[1] = ns.FlightPath and ns.FlightPath(leg) or straight
                end
            end
            parts[#parts + 1] = part
        end
    end
    if #parts > 0 then return parts, Num(route.seconds) end
end

-- The way from the hero to the nearest target. From Shortest Path 1.50.3 (API 2.15), the route a
-- journey would take (PlanRoute: hearthstone, teleports, flights, boats and walks, with places
-- and bends; our request, its #1445), without starting one. Before that, a walk (WalkPath), from
-- "player" from 1.49.0 (API 2.13: the player's floor, our #1409) or from the map position.
local function AskWalk(sp)
    local api = SPF()
    if not api then W.reason = "Shortest Path Forever is not loaded"; return end
    local key = Key(sp)
    if W.pending == key or Now() - W.askedAt < ASK_GAP then return end
    if W.failKey == key and Now() - (W.failAt or 0) < RETRY then return end
    local minor = api.version == 2 and (tonumber(api.minor) or 0) or 0
    local plan = minor >= 15 and type(api.PlanRoute) == "function"
    local live = minor >= 13
    local from = live and "player" or HerePlace()
    if not from then return end
    W.askedAt, W.pending = Now(), key
    local function Done(answer, reason)
        if W.pending ~= key then return end
        W.pending = nil
        local parts, seconds
        if plan then
            parts, seconds = Parts(answer)
        else
            local pts = Canvas(answer)
            if pts then parts = { { mode = "walk", polys = { pts }, dots = true } } end
        end
        if parts then
            W.walk, W.reason = { key = key, parts = parts, seconds = seconds, prog = 1, planned = plan }, nil
        else
            W.reason, W.failKey, W.failAt = tostring(reason or "no path"), key, Now()
            if W.walk and W.walk.key ~= key then W.walk = nil end
        end
        if Refresh then Refresh() end
    end
    local ask = plan and api.PlanRoute or api.WalkPath
    local ok, cancel, why = pcall(ask, OWNER, from, Place(sp), Done)
    if live and ok and not cancel and why == "unavailable" then
        local here = HerePlace()
        if here then from = here; ok, cancel, why = pcall(ask, OWNER, here, Place(sp), Done) end
    end
    W.from = from == "player" and "your floor" or "your map position"
    if not (ok and cancel) then
        W.pending = nil
        W.reason, W.failKey, W.failAt = tostring(ok and why or "error"), key, Now()
    end
end

-- walks between the other targets: one at a time, kept until the step changes
local function AskLeg()
    local api = SPF()
    if not api or W.legBusy then return end
    local job = table.remove(W.legQ, 1)
    if not job then return end
    local key = job.key
    W.legBusy = key
    local function Done(path)
        if W.legBusy ~= key then return end
        W.legBusy = nil
        W.legs[key] = Canvas(path) or false
        if Refresh then Refresh() end
        AskLeg()
    end
    local ok, cancel = pcall(api.WalkPath, LEG_OWNER, Place(job.a), Place(job.b), Done)
    if not (ok and cancel) then
        W.legBusy = nil
        W.legs[key] = false
        AskLeg()
    end
end
local function Leg(a, b)
    local key = Key(a) .. ">" .. Key(b)
    local leg = W.legs[key]
    if leg ~= nil then return leg or nil end
    if W.legBusy ~= key then
        for _, j in ipairs(W.legQ) do if j.key == key then return end end
        W.legQ[#W.legQ + 1] = { key = key, a = a, b = b }
    end
end
-- a new step: its walks between targets are no longer wanted
local function ForgetLegs()
    W.legs, W.legQ, W.legBusy = {}, {}, nil
end

-- how far along its first walk the hero is: the walk point nearest the hero, searched a little way
-- ahead of the last one, and how far off it the hero is
local function Progress(w, pts, hx, hy)
    local best, bd = w.prog, nil
    for j = w.prog, math.min(#pts / 2, w.prog + AHEAD) do
        local d = (pts[2 * j - 1] - hx) ^ 2 + (pts[2 * j] - hy) ^ 2
        if not bd or d < bd then best, bd = j, d end
    end
    w.prog, w.off = best, bd and sqrt(bd) or 0
end

local function Shapes()
    st.polys, st.areas, st.heroPoly, st.lead = {}, {}, nil, nil
    local M = Map()
    if not M then return end
    local pts = {}
    for _, sp in ipairs(st.spots) do
        local dm, dx, dy = Where(sp)
        local cx, cy = M.ToCanvas(dm, dx, dy)
        if cx then
            pts[#pts + 1] = { cx, cy, sp }
            local y = sp.r and sp.r > 0 and Yards(dm)
            if y then
                local rx, ry = sp.r * y[1], sp.r * y[2]
                st.areas[#st.areas + 1] = { cx, cy, rx, ry }
                local p = Poly(RING_A, 1.5)
                p.area = true
                for k = 0, SEGS do
                    local t = k / SEGS * 2 * pi
                    p[#p + 1] = cx + rx * cos(t); p[#p + 1] = cy + ry * sin(t)
                end
            end
        end
    end
    if #pts == 0 then return end
    -- from the hero to the nearest, then always on to the nearest one left
    local hx, hy = M.Hero()
    local here = HeroContinent()
    local fx, fy = hx, hy
    if not fx then fx, fy = pts[1][1], pts[1][2] end
    local left, order = {}, {}
    for i = 1, #pts do left[i] = pts[i] end
    while #left > 0 do
        local bi, bd
        for i, q in ipairs(left) do
            local d = (q[1] - fx) ^ 2 + (q[2] - fy) ^ 2
            if not bd or d < bd then bi, bd = i, d end
        end
        local q = table.remove(left, bi)
        order[#order + 1] = q
        fx, fy = q[1], q[2]
    end
    local first = order[1]
    local there = ContinentOf(first[3].m)
    local same = not here or not there or here == there
    local w = W.walk
    if w and w.key ~= Key(first[3]) then w = nil end
    st.wantWalk = nil
    if hx and not InInstance() and (same or w or (SPF() and (tonumber(SPF().minor) or 0) >= 15)) then
        if w then
            -- The route is built here once (and again when it changes, the map zooms, or the hero
            -- has walked CUT_STEP of its points); between, Tick follows the hero with one line
            -- (HeroLine) and keeps the progress. The first walk is drawn from where the hero is now
            -- on; later parts recede, as on Shortest Path's map.
            local lead = w.parts[1]
            local pts = lead.polys[1]
            if lead.mode == "walk" and pts then
                Progress(w, pts, hx, hy)
                w.cut = w.prog
                local p = Poly(1, 2.5)
                p.dots, p.part = lead.dots, lead
                for j = w.cut, #pts / 2 do p[#p + 1] = pts[2 * j - 1]; p[#p + 1] = pts[2 * j] end
                if #p == 2 then p[3], p[4] = p[1], p[2] end
                st.heroPoly = p
                st.lead = { walk = pts, w = w, spot = first[3] }
            else
                -- a teleport cast here, a flight from here: from where it starts
                w.off = pts and sqrt((pts[1] - hx) ^ 2 + (pts[2] - hy) ^ 2) or 0
                for _, q0 in ipairs(lead.polys) do
                    local q = Poly(1, 2.5)
                    q.color, q.part = lead.color, lead
                    for i = 1, #q0 do q[i] = q0[i] end
                end
                if pts then st.lead = { x = pts[1], y = pts[2], w = w, spot = first[3] } end
            end
            if w.off > OFF then st.wantWalk = first[3] end
            for k = 2, #w.parts do
                local part = w.parts[k]
                for _, q0 in ipairs(part.polys) do
                    local q = Poly(LATER_A, 2.5)
                    q.color, q.dots, q.part = part.color, part.dots, part
                    for i = 1, #q0 do q[i] = q0[i] end
                end
            end
        else
            st.wantWalk = first[3]
            if same then st.lead = { x = first[1], y = first[2], straight = true, spot = first[3] } end
        end
    end
    for k = 2, math.min(#order, MAX_LEGS + 1) do
        local a, b = order[k - 1], order[k]
        local p = Poly(LATER_A, 2)
        local leg = Leg(a[3], b[3])
        if leg then
            p.dots = true                   -- (a walk: breadcrumbs, as the route's walks)
            for i = 1, #leg do p[i] = leg[i] end
        else
            p[1], p[2], p[3], p[4] = a[1], a[2], b[1], b[2]
        end
    end
    for k = MAX_LEGS + 2, #order do
        local p = Poly(LATER_A, 2)
        p[1], p[2], p[3], p[4] = order[k - 1][1], order[k - 1][2], order[k][1], order[k][2]
    end
end

-- what Shapes found wanting: the hero's walk, then the legs (asked outside Shapes, as an answer
-- may come at once and draw again)
local function Ask()
    if not On(CAT_PATH) then return end
    if st.wantWalk then AskWalk(st.wantWalk) end
    AskLeg()
end

---------------------------------------------------------------------------
-- Drawing: CloudeMap-style line pairs (dark outline, colour) on our own frame under the pins,
-- anchored to CloudeMap's pin layer so they pan with it
---------------------------------------------------------------------------
local function Line(i)
    local l = st.lines[i]
    if not l then
        l = { o = st.frame:CreateLine(nil, "ARTWORK", nil, 1), c = st.frame:CreateLine(nil, "ARTWORK", nil, 2) }
        st.lines[i] = l
    end
    return l
end
local function Disc(i)
    local d = st.discs[i]
    if not d then
        d = st.frame:CreateTexture(nil, "BACKGROUND")
        d:SetTexture(MEDIA .. "circle")
        st.discs[i] = d
    end
    return d
end

-- walks are round breadcrumbs, as on Shortest Path's own map and CloudeMap_ShortestPath's: a
-- coloured dot over a slightly larger dark one (Shortest Path's media\Dot, from its own folder)
local DOT = "Interface\\AddOns\\ShortestPathForever\\media\\Dot"
local DOT_SIZE, DOT_RIM, DOT_GAP = 6, 9, 11     -- screen pixels: dot, its dark rim, centre to centre
local MAX_DOTS = 1200
local function Dot(i)
    st.dots = st.dots or {}
    local d = st.dots[i]
    if not d then
        d = { o = st.frame:CreateTexture(nil, "ARTWORK", nil, 1), c = st.frame:CreateTexture(nil, "ARTWORK", nil, 2) }
        d.o:SetTexture(DOT); d.o:SetSize(DOT_RIM, DOT_RIM)
        d.c:SetTexture(DOT); d.c:SetSize(DOT_SIZE, DOT_SIZE)
        st.dots[i] = d
    end
    return d
end

local Tick, HeroLine
local function Frame(view, level)
    if st.frame then return st.frame end
    local f = CreateFrame("Frame", nil, view)
    f:SetAllPoints(view)
    f:SetFrameLevel(level)              -- (our own frame) just under the pins
    f:EnableMouse(false)
    f:SetScript("OnUpdate", function(_, el) Tick(el) end)   -- runs only while CloudeMap is shown
    st.frame = f
    return f
end

local function Near(ax, ay, bx, by) return (ax - bx) ^ 2 + (ay - by) ^ 2 <= MATCH * MATCH end
-- whether one of our route's parts is a leg of the journey too: the same kind, from and to the
-- same places (the walk under way: to the same place, as both start where the hero was)
local function SameLeg(part, journey)
    if not (part and part.fx and part.tx and journey) then return false end
    for _, leg in ipairs(journey.legs) do
        if leg.mode == part.mode and Near(part.tx, part.ty, leg.tx, leg.ty)
            and (Near(part.fx, part.fy, leg.fx, leg.fy) or (leg.first and part == (W.walk and W.walk.parts[1]))) then
            return true
        end
    end
    return false
end

local function Draw()
    local M = Map()
    if not M then return end
    local view, layer, sc, level = M.View()
    if not view then return end
    Frame(view, level)
    local used, nd, dots = 0, 0, 0
    local areasOn, pathOn = On(CAT_AREA), On(CAT_PATH)
    local r, g, b = ACCENT[1], ACCENT[2], ACCENT[3]
    local canDot = SPF() ~= nil                     -- (the dot texture is Shortest Path's)
    if areasOn then
        for _, a in ipairs(st.areas or {}) do
            nd = nd + 1
            local d = Disc(nd)
            d:ClearAllPoints()
            d:SetSize(max(1, 2 * a[3] * sc), max(1, 2 * a[4] * sc))
            d:SetPoint("CENTER", layer, "TOPLEFT", a[1] * sc, -a[2] * sc)
            d:SetVertexColor(r, g, b, AREA_A)
            d:Show()
        end
    end
    -- the journey's walk under way in screen pixels, by cells, for finding where ours runs along it
    local journey = pathOn and st.journey or nil
    local cells, CELL = nil, 16
    if journey and journey.guide then
        cells = {}
        local line = journey.guide
        for i = 1, #line - 3, 2 do
            local ax, ay, bx, by = line[i] * sc, -line[i + 1] * sc, line[i + 2] * sc, -line[i + 3] * sc
            local len = sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
            local seg = { ax, ay, bx, by, len }
            local steps = math.min(4000, floor(len / CELL) + 1)
            local seen = {}
            for k = 0, steps do
                local t = steps > 0 and k / steps or 0
                local key = floor((ax + (bx - ax) * t) / CELL) .. ":" .. floor((ay + (by - ay) * t) / CELL)
                if not seen[key] then
                    seen[key] = true
                    local c = cells[key]
                    if not c then c = {}; cells[key] = c end
                    c[#c + 1] = seg
                end
            end
        end
    end
    local function OnGuide(x, y, dx, dy)
        local cx, cy = floor(x / CELL), floor(y / CELL)
        for i = -1, 1 do
            for j = -1, 1 do
                local c = cells[(cx + i) .. ":" .. (cy + j)]
                if c then
                    for _, seg in ipairs(c) do
                        local ax, ay, bx, by, len = seg[1], seg[2], seg[3], seg[4], seg[5]
                        if len > 0 then
                            local ux, uy = (bx - ax) / len, (by - ay) / len
                            local t = math.max(0, math.min(len, (x - ax) * ux + (y - ay) * uy))
                            local px, py = ax + ux * t - x, ay + uy * t - y
                            if px * px + py * py <= SHARED * SHARED and math.abs(dx * ux + dy * uy) > 0.7 then return true end
                        end
                    end
                end
            end
        end
        return false
    end
    for _, p in ipairs(st.polys) do
        local w = p.w
        if (p.area and areasOn) or (not p.area and pathOn) then
            -- a line has many points: one at least every STEP screen pixels (and the last)
            local xs, ys = { p[1] * sc }, { -p[2] * sc }
            local n = #p
            for i = 3, n - 1, 2 do
                local bx, by = p[i] * sc, -p[i + 1] * sc
                if i + 1 == n or (bx - xs[#xs]) ^ 2 + (by - ys[#ys]) ^ 2 >= STEP * STEP then
                    xs[#xs + 1], ys[#ys + 1] = bx, by
                end
            end
            local asDots = p.dots and canDot
            -- beside the journey where it is the same: by the width of both (two dots' rims, or two
            -- lines' outlines), to the right of our way, so they touch
            if journey and not p.area and #xs > 1 then
                local whole = SameLeg(p.part, journey)
                local touch = asDots and DOT_RIM or TOUCH
                local ox, oy = {}, {}
                for k = 1, #xs do
                    local k0, k1 = math.max(1, k - 1), math.min(#xs, k + 1)
                    local dx, dy = xs[k1] - xs[k0], ys[k1] - ys[k0]
                    local d = sqrt(dx * dx + dy * dy)
                    if d > 0 and (whole or (cells and p.dots and OnGuide(xs[k], ys[k], dx / d, dy / d))) then
                        ox[k], oy[k] = -dy / d * touch, dx / d * touch
                    end
                end
                for k = 1, #xs do
                    if ox[k] then xs[k], ys[k] = xs[k] + ox[k], ys[k] + oy[k] end
                end
            end
            local c = p.color or (p.area and ACCENT) or WAY
            if asDots then
                -- breadcrumbs from the start, one every DOT_GAP pixels (wider on a walk too long for MAX_DOTS)
                local total = 0
                for k = 2, #xs do total = total + sqrt((xs[k] - xs[k - 1]) ^ 2 + (ys[k] - ys[k - 1]) ^ 2) end
                local gap = math.max(DOT_GAP, total / math.max(1, MAX_DOTS - dots))
                local carry = 0
                for k = 2, #xs do
                    local ax, ay, bx, by = xs[k - 1], ys[k - 1], xs[k], ys[k]
                    local len = sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
                    local at = carry
                    while at <= len and dots < MAX_DOTS do
                        local t = len > 0 and at / len or 0
                        dots = dots + 1
                        local d = Dot(dots)
                        local x, y = ax + (bx - ax) * t, ay + (by - ay) * t
                        d.o:ClearAllPoints(); d.o:SetPoint("CENTER", layer, "TOPLEFT", x, y)
                        d.c:ClearAllPoints(); d.c:SetPoint("CENTER", layer, "TOPLEFT", x, y)
                        d.o:SetVertexColor(0, 0, 0, 0.7 * p.a)
                        d.c:SetVertexColor(c[1], c[2], c[3], p.a)
                        d.o:Show(); d.c:Show()
                        at = at + gap
                    end
                    carry = at - len
                end
            else
                for k = 2, #xs do
                    if used >= MAX_LINES then break end
                    used = used + 1
                    local l = Line(used)
                    local ax, ay, bx, by = xs[k - 1], ys[k - 1], xs[k], ys[k]
                    l.o:SetThickness(w * 2); l.c:SetThickness(w)
                    l.o:SetStartPoint("TOPLEFT", layer, ax, ay); l.o:SetEndPoint("TOPLEFT", layer, bx, by)
                    l.c:SetStartPoint("TOPLEFT", layer, ax, ay); l.c:SetEndPoint("TOPLEFT", layer, bx, by)
                    l.o:SetColorTexture(0, 0, 0, 0.7 * p.a)
                    l.c:SetColorTexture(c[1], c[2], c[3], p.a)
                    l.o:Show(); l.c:Show()
                end
            end
        end
    end
    for i = used + 1, st.shown do st.lines[i].o:Hide(); st.lines[i].c:Hide() end
    for i = dots + 1, st.dotsShown or 0 do st.dots[i].o:Hide(); st.dots[i].c:Hide() end
    for i = nd + 1, st.nDisc do st.discs[i]:Hide() end
    st.shown, st.dotsShown, st.nDisc, st.scale = used, dots, nd, sc
    st.drawn = true
    HeroLine()
end

-- The one thing that follows the hero between rebuilds: a line from the hero to where the way
-- goes on (the walk point the hero has reached, when the hero is off the walk; the start of a
-- flight or teleport; the target itself, for a straight way). Two calls per update.
function HeroLine()
    local L, M = st.lead, Map()
    local l = st.heroLine
    local view, layer, sc
    if M then view, layer, sc = M.View() end    -- (not "M and M.View()": and/or keep one value)
    if not (L and view and sc and st.frame and On(CAT_PATH)) then
        if l then l.o:Hide(); l.c:Hide() end
        return
    end
    local hx, hy = M.Hero()
    local tx, ty
    if hx and L.walk then
        local j = L.w.prog
        tx, ty = L.walk[2 * j - 1], L.walk[2 * j]
        if (tx - hx) ^ 2 + (ty - hy) ^ 2 < CONNECT * CONNECT then tx = nil end
    elseif hx then
        tx, ty = L.x, L.y
    end
    if not tx then
        if l then l.o:Hide(); l.c:Hide() end
        return
    end
    if not l then
        l = { o = st.frame:CreateLine(nil, "ARTWORK", nil, 1), c = st.frame:CreateLine(nil, "ARTWORK", nil, 2) }
        l.o:SetThickness(5); l.c:SetThickness(2.5)
        l.o:SetColorTexture(0, 0, 0, 0.7)
        l.c:SetColorTexture(WAY[1], WAY[2], WAY[3], 1)
        st.heroLine = l
    end
    l.o:SetStartPoint("TOPLEFT", layer, hx * sc, -hy * sc); l.o:SetEndPoint("TOPLEFT", layer, tx * sc, -ty * sc)
    l.c:SetStartPoint("TOPLEFT", layer, hx * sc, -hy * sc); l.c:SetEndPoint("TOPLEFT", layer, tx * sc, -ty * sc)
    l.o:Show(); l.c:Show()
end

---------------------------------------------------------------------------
-- Reading and publishing
---------------------------------------------------------------------------
local function Signature(spots)
    local t = {}
    for _, sp in ipairs(spots) do
        local ic = SpotIcon(sp)
        t[#t + 1] = sp.m .. ":" .. sp.x .. ":" .. sp.y .. ":" .. tostring(sp.r) .. ":" .. tostring(ic.atlas or ic.texture)
    end
    return table.concat(t, "|")
end

local function Publish()
    local cm = CM()
    local pins = {}
    for _, sp in ipairs(st.spots) do
        local icon = SpotIcon(sp)
        local dm, dx, dy = Where(sp)
        pins[#pins + 1] = { map = dm, x = dx, y = dy, atlas = icon.atlas, texture = icon.texture,
            name = "FlowUp", spot = sp, onEnter = Enter, onLeave = Leave, onClick = Click }
    end
    cm.SetPins(CAT, pins)
end

local function Read()
    st.reads = st.reads + 1
    st.readAt = Now()
    local step, live = nil, {}
    if not OwnPinOff() then
        for _, f in ipairs(AllPins()) do
            if Shown(f) then
                local sp = rawget(f, "sp")
                step = step or sp.s
                if sp.s == step then
                    live[sp.tg or sp] = true
                end
            end
        end
    end
    if step then
        st.step, st.src = step, "FlowUp's minimap pins"
    elseif OwnPinOff() then
        st.step, st.src = nil, "none (FlowUp's own map pin is off: CloudeMap shows the game's waypoint)", nil
    elseif st.step then
        -- nothing on the minimap: the step is elsewhere (another continent, or we are in an
        -- instance), or FlowUp has none. On the step's own continent, it has none.
        local first = StepSpots(st.step, live)[1]
        local here = not InInstance() and HeroContinent()
        if not first or (here and here == ContinentOf(first.m)) then
            st.step, st.src = nil, "none"
        else
            st.src = "kept from earlier (the target is not on this continent)"
        end
    end
    local spots = st.step and StepSpots(st.step, live) or {}
    local sig = Signature(spots)
    st.spots = spots
    local changed = sig ~= st.sig
    if changed then
        st.sig = sig
        ForgetLegs()
        Publish()
    end
    if changed or not st.drawn then Shapes(); Draw() end
    Ask()
    local hx, hy = Map().Hero()
    st.rx, st.ry = hx, hy            -- (where FlowUp was read; the follow position is Tick's own)
end

-- a read a little after a game event, once FlowUp has dealt with it (one at a time)
local pending = false
function Later()
    if pending or not (C_Timer and C_Timer.After) then return end
    pending = true
    C_Timer.After(0.4, function() pending = false; pcall(Read) end)
end

-- While CloudeMap is shown: the hero's end of the line follows the hero. FlowUp ticks some steps
-- by place (arriving somewhere), which no game event announces, so a walk of some distance also
-- reads FlowUp's pins again.
local acc = 0
function Tick(el)
    acc = acc + (el or 0)
    if acc < HERO_EVERY then return end
    acc = 0
    if not st.hooked then return end
    local M = Map()
    local hx, hy = M.Hero()
    if not hx then return end
    local _, _, sc = M.View()
    sc = sc or 1
    if not st.rx or (((hx - st.rx) ^ 2 + (hy - st.ry) ^ 2) >= READ_MOVED * READ_MOVED and Now() - (st.readAt or 0) >= READ_GAP) then
        pcall(Read)
    end
    local L = st.lead
    if L and (not st.hx or ((hx - st.hx) ^ 2 + (hy - st.hy) ^ 2) * sc * sc >= MOVED * MOVED) then
        st.hx, st.hy = hx, hy
        if L.walk then
            local w = L.w
            Progress(w, L.walk, hx, hy)
            if w.off > OFF then st.wantWalk = L.spot end
            if w.prog - w.cut >= CUT_STEP then
                Shapes(); Draw()            -- (the walked part cut off: a rebuild every CUT_STEP points)
                return
            end
        elseif L.w then
            L.w.off = sqrt((L.x - hx) ^ 2 + (L.y - hy) ^ 2)
            if L.w.off > OFF then st.wantWalk = L.spot end
        end
        HeroLine()
    end
    if st.wantWalk then Ask() end
end

---------------------------------------------------------------------------
-- Hooking up, once both addons are there
---------------------------------------------------------------------------
local function Redraw(scale)
    if scale ~= st.scale then Shapes(); Draw(); Ask() end
end
function Refresh() Shapes(); Draw(); AskLeg() end

local function Status()
    local n = 0
    for _, f in ipairs(AllPins()) do if Shown(f) then n = n + 1 end end
    local walk
    if not SPF() then walk = "straight (Shortest Path Forever is not loaded)"
    elseif W.walk then
        local modes = {}
        for _, part in ipairs(W.walk.parts) do modes[#modes + 1] = tostring(part.mode) end
        local t = W.walk.seconds and (" %d:%02d"):format(floor(W.walk.seconds / 60), floor(W.walk.seconds % 60)) or ""
        walk = ("Shortest Path's %s from %s: %s%s%s"):format(W.walk.planned and "route" or "walk", W.from or "you",
            table.concat(modes, " > "), t, W.pending and ", asking again" or "")
    elseif W.pending then walk = "asking Shortest Path"
    else walk = "straight (" .. tostring(W.reason or "nothing asked yet") .. ")" end
    local legs = 0
    for _, l in pairs(W.legs) do if l then legs = legs + 1 end end
    return ("FlowUp: %d targets, step from %s, %d FlowUp minimap pins shown, %d lines, %d reads, way: %s, %d legs walked"):format(
        #st.spots, st.src, n, st.shown or 0, st.reads, walk, legs)
end

local function Hook()
    local cm, M = CM(), Map()
    if st.hooked or not (cm and M and M.version >= 1) then return end
    cm.RegisterCategory(CAT, { name = "FlowUp: guide targets", addon = "FlowUp", order = 440, minScale = 0,
        size = 22, minSize = MIN_PIN, always = true, texture = OWN_PIN })
    M.OnRedraw(Redraw)
    cm.RegisterCategory(CAT_AREA, { name = "FlowUp: target areas", addon = "FlowUp", order = 441, noCount = true })
    cm.RegisterCategory(CAT_PATH, { name = "FlowUp: way to the targets", addon = "FlowUp", order = 442, noCount = true })
    M.OnToggle(function(id)
        if id == CAT_PATH then st.journey = On(CAT_PATH) and JourneyNow() or nil end
        if id == CAT_AREA or id == CAT_PATH then Draw(); Ask() end
    end)
    M.Status(Status)
    -- Shortest Path's journey changing (a public callback, read only): our way moves beside it again
    local api = SPF()
    if api and type(api.Subscribe) == "function" then
        pcall(api.Subscribe, function()
            if On(CAT_PATH) then st.journey = JourneyNow(); Draw() end
        end)
    end
    st.journey = On(CAT_PATH) and JourneyNow() or nil
    st.hooked = true
    Read()
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "QUEST_LOG_UPDATE",
    "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS", "PLAYER_LEVEL_UP",
    "PLAYER_REGEN_ENABLED" }) do         -- (out of combat: Shortest Path answers again)
    pcall(f.RegisterEvent, f, e)
end
f:SetScript("OnEvent", function(_, e)
    if e == "PLAYER_LOGIN" then pcall(Hook) return end
    if st.hooked then Later() end
end)
ns.Read, ns.Status, ns.Deepest = Read, Status, Deepest
