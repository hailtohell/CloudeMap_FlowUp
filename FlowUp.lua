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
local BLUE, TINT = { 0.1, 0.35, 1 }, 0.35   -- the route's other legs (drawn by CloudeMap_ShortestPath): its colour for each, this much bluer
local MIN_PIN = 16
local SEGS = 48                         -- segments of an area's outline
local AREA_A, RING_A = 0.13, 0.8
local LATER_A = 0.45                    -- later legs, and the way between the other targets, recede
local MAX_LINES = 1500
local HERO_EVERY = 0.2                  -- while CloudeMap is shown: how often the hero's end is checked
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
    for _, leg in ipairs(w.legs) do
        if type(leg.text) == "string" and not Secret(leg.text) and #steps < 12 then steps[#steps + 1] = leg.text end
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
-- Shapes in canvas units, drawn by this plugin: each area's ring and disc, and the way as straight
-- lines (from the hero to the nearest target: HeroLine; then on through the others, nearest first),
-- as FlowUp itself goes target by target. With CloudeMap_ShortestPath, it draws the way instead.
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
-- The route, only with CloudeMap_ShortestPath (Andy, 2026-12-02: this plugin works on its own; with
-- CloudeMap_ShortestPath, its interface draws the way). The route comes from Shortest Path Forever
-- (which CloudeMap_ShortestPath needs): PlanRoute (API 2.15, its 1.50.3) for the whole way, else
-- WalkPath (2.7) for the walk; from "player" (2.13: the player's floor). This plugin keeps it
-- following the hero (the walked part cut, a leg dropped on arriving, boarding and landing) and
-- hands it to CloudeMap_ShortestPath.ShowRoute each time it changes; that draws it as it draws the
-- journey (dots, flight paths, ship routes, later legs fainter), in FlowUp's blue, beside the
-- journey where both are the same leg.
---------------------------------------------------------------------------
local OWNER, LEG_OWNER = "CloudeMap_FlowUp", "CloudeMap_FlowUp legs"
local ASK_GAP = 2           -- seconds between two asks for the hero's route
local RETRY = 10            -- after a failed ask for a target, before asking again
local OFF = 2               -- canvas units (about 23 yards) off the walk before a new route is asked for
local AHEAD = 40            -- walk points looked at ahead of the hero's progress
local MAX_LEGS = 8          -- walks between the other targets, at most
local W = { askedAt = -1e9, legs = {}, legQ = {} }
st.walks = W

-- CloudeMap_ShortestPath's interface, version 1 or later, with ShowRoute
local function CMSP()
    local t = rawget(_G, "CloudeMap_ShortestPath")
    if type(t) == "table" and (tonumber(t.version) or 0) >= 1 and type(t.ShowRoute) == "function" then return t end
end
-- Shortest Path's API, used only alongside CloudeMap_ShortestPath
local function SPF()
    if not CMSP() then return end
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
-- The map a point really lies on: a place named on a zone (Dun Morogh) inside a city CloudeMap
-- draws bigger, on top, with its own map (Ironforge) is moved onto the city's map, where CloudeMap
-- places the hero. Maps CloudeMap does not draw (caves) are lifted back up by its ToCanvas.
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
-- a walk's waypoints on the canvas (flat x1, y1, ...), for following the hero along it, and for each
-- point there the waypoint it came from
local function Canvas(waypoints)
    local M = Map()
    if type(waypoints) ~= "table" then return end
    local pts, from = {}, {}
    for i, w in ipairs(waypoints) do
        if type(w) == "table" and Num(w.map) and Num(w.x) and Num(w.y) then
            local cx, cy = M.ToCanvas(Deepest(w.map, w.x, w.y))
            if cx then pts[#pts + 1] = cx; pts[#pts + 1] = cy; from[#pts / 2] = i end
        end
    end
    if #pts >= 4 then return pts, from end
end
local function PlaceXY(pl)
    if type(pl) ~= "table" or not (Num(pl.map) and Num(pl.x) and Num(pl.y)) then return end
    return Map().ToCanvas(Deepest(pl.map, pl.x, pl.y))
end
-- the route's first leg, ready to follow: a walk's points (and their waypoints), or where it starts
local function Lead(w)
    local leg = w.legs[1]
    w.pts, w.from, w.sx, w.sy = nil, nil, nil, nil
    w.prog, w.cut, w.off = 1, 1, 0
    if not leg then return end
    if leg.mode == "walk" then w.pts, w.from = Canvas(leg.waypoints) end
    if not w.pts then w.sx, w.sy = PlaceXY(leg.from) end
end

local function OnTaxi()
    if not UnitOnTaxi then return false end
    local ok, v = pcall(UnitOnTaxi, "player")
    return ok and True(v)
end

local Refresh               -- (after an answer: shapes, drawing and the route handed on again)
local function AskWalk(sp)
    local api = SPF()
    if not api then
        W.reason = CMSP() and "Shortest Path Forever is not loaded" or "CloudeMap: Shortest Path is not loaded"
        return
    end
    if OnTaxi() then return end                  -- (Shortest Path plans nothing in flight; asked on landing)
    local key = Key(sp)
    if W.pending == key or Now() - W.askedAt < ASK_GAP then return end
    if W.failKey == key and Now() - (W.failAt or 0) < RETRY then return end
    local minor = api.version == 2 and (tonumber(api.minor) or 0) or 0
    local plan = minor >= 15 and type(api.PlanRoute) == "function"
    local live = minor >= 13
    local from = live and "player" or HerePlace()
    if not from then return end
    local to = Place(sp)
    W.askedAt, W.pending = Now(), key
    local function Done(answer, reason)
        if W.pending ~= key then return end
        W.pending = nil
        local legs, seconds
        if plan and type(answer) == "table" and type(answer.legs) == "table" then
            legs, seconds = {}, Num(answer.seconds)
            for _, leg in ipairs(answer.legs) do if type(leg) == "table" then legs[#legs + 1] = leg end end
        elseif not plan and type(answer) == "table" and type(answer.waypoints) == "table" and #answer.waypoints > 1 then
            local wp = answer.waypoints
            legs = { { mode = "walk", from = wp[1], to = wp[#wp], waypoints = wp } }
        end
        if legs and #legs > 0 then
            local w = { key = key, legs = legs, seconds = seconds, planned = plan }
            Lead(w)
            W.walk, W.reason = w, nil
        else
            W.reason, W.failKey, W.failAt = tostring(reason or "no path"), key, Now()
            if W.walk and W.walk.key ~= key then W.walk = nil end
        end
        if Refresh then Refresh() end
    end
    local ask = plan and api.PlanRoute or api.WalkPath
    local ok, cancel, why = pcall(ask, OWNER, from, to, Done)
    if live and ok and not cancel and why == "unavailable" then
        local here = HerePlace()
        if here then from = here; ok, cancel, why = pcall(ask, OWNER, here, to, Done) end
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
        local wp = type(path) == "table" and type(path.waypoints) == "table" and #path.waypoints > 1 and path.waypoints
        W.legs[key] = wp or false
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
local function Progress(w, hx, hy)
    local pts = w.pts
    local best, bd = w.prog, nil
    for j = w.prog, math.min(#pts / 2, w.prog + AHEAD) do
        local d = (pts[2 * j - 1] - hx) ^ 2 + (pts[2 * j] - hy) ^ 2
        if not bd or d < bd then best, bd = j, d end
    end
    w.prog, w.off = best, bd and sqrt(bd) or 0
end

-- The route handed to CloudeMap_ShortestPath: the first walk from the point the hero has reached,
-- then the rest, then the walks between the other targets (fainter, as later legs); or taken back
local ROUTE_OPTS = { colour = WAY, tint = BLUE, tintBy = TINT, full = 1, later = LATER_A }
local function Show()
    local cm = CMSP()
    if not cm then return end
    local w = st.route
    if not (w and On(CAT_PATH)) then
        if st.shownRoute then pcall(cm.HideRoute, OWNER); st.shownRoute = nil end
        return
    end
    local legs = {}
    for i, leg in ipairs(w.legs) do
        if i == 1 and w.pts and w.cut > 1 and type(leg.waypoints) == "table" then
            local wp = {}
            for j = math.min(w.from[w.cut] or 1, #leg.waypoints - 1), #leg.waypoints do wp[#wp + 1] = leg.waypoints[j] end
            legs[1] = { mode = leg.mode, from = wp[1] or leg.from, to = leg.to, seconds = leg.seconds, waypoints = wp }
        else
            legs[#legs + 1] = leg
        end
    end
    for _, leg in ipairs(st.groupLegs or {}) do legs[#legs + 1] = leg end
    local ok, done = pcall(cm.ShowRoute, OWNER, { legs = legs }, ROUTE_OPTS)
    st.shownRoute = ok and done and true or nil
end

local function Shapes()
    st.polys, st.areas, st.lead, st.route, st.groupLegs = {}, {}, nil, nil, nil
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
    st.wantWalk = nil
    if #pts == 0 then Show() return end
    -- from the hero to the nearest, then always on to the nearest one left
    local hx, hy = M.Hero()
    st.heroless = not hx            -- (built before the hero was placed: Tick builds again once it is)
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
    local routed = CMSP() ~= nil and SPF() ~= nil
    local w = routed and W.walk or nil
    if w and w.key ~= Key(first[3]) then w = nil end
    if hx and not InInstance() then
        if w then
            -- Shortest Path's route, drawn by CloudeMap_ShortestPath; Tick follows the hero along it
            st.route = w
            if w.pts then
                Progress(w, hx, hy)
                w.cut = w.prog
                st.lead = { w = w, spot = first[3] }
            elseif w.sx then
                w.off = sqrt((w.sx - hx) ^ 2 + (w.sy - hy) ^ 2)
                st.lead = { x = w.sx, y = w.sy, w = w, spot = first[3] }
            end
            if w.off > OFF then st.wantWalk = first[3] end
        else
            if routed and (same or (tonumber(SPF().minor) or 0) >= 15) then st.wantWalk = first[3] end
            if same then st.lead = { x = first[1], y = first[2], straight = true, spot = first[3] } end
        end
    end
    -- on through the other targets: with a route, their walks go to CloudeMap_ShortestPath with it;
    -- otherwise straight, drawn here
    if st.route then
        st.groupLegs = {}
        for k = 2, math.min(#order, MAX_LEGS + 1) do
            local a, b = order[k - 1][3], order[k][3]
            local wp = Leg(a, b)
            st.groupLegs[#st.groupLegs + 1] = { mode = "walk", from = Place(a), to = Place(b), waypoints = wp }
        end
    else
        for k = 2, #order do
            local p = Poly(LATER_A, 2)
            p[1], p[2], p[3], p[4] = order[k - 1][1], order[k - 1][2], order[k][1], order[k][2]
        end
    end
    Show()
end

-- what Shapes found wanting: the hero's route, then the walks between targets (asked outside
-- Shapes, as an answer may come at once and draw again)
local function Ask()
    if not On(CAT_PATH) then return end
    if st.wantWalk then AskWalk(st.wantWalk) end
    if st.route then AskLeg() end
end

---------------------------------------------------------------------------
-- Drawing (ours: the areas and the straight way): CloudeMap-style line pairs (dark outline, colour)
-- on our own frame under the pins, anchored to CloudeMap's pin layer so they pan with it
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

local function Draw()
    local M = Map()
    if not M then return end
    local view, layer, sc, level = M.View()
    if not view then return end
    Frame(view, level)
    local used, nd = 0, 0
    local areasOn, pathOn = On(CAT_AREA), On(CAT_PATH)
    if areasOn then
        for _, a in ipairs(st.areas or {}) do
            nd = nd + 1
            local d = Disc(nd)
            d:ClearAllPoints()
            d:SetSize(max(1, 2 * a[3] * sc), max(1, 2 * a[4] * sc))
            d:SetPoint("CENTER", layer, "TOPLEFT", a[1] * sc, -a[2] * sc)
            d:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3], AREA_A)
            d:Show()
        end
    end
    for _, p in ipairs(st.polys) do
        if (p.area and areasOn) or (not p.area and pathOn) then
            local c = p.area and ACCENT or WAY
            for i = 1, #p - 3, 2 do
                if used >= MAX_LINES then break end
                used = used + 1
                local l = Line(used)
                local ax, ay, bx, by = p[i] * sc, -p[i + 1] * sc, p[i + 2] * sc, -p[i + 3] * sc
                l.o:SetThickness(p.w * 2); l.c:SetThickness(p.w)
                l.o:SetStartPoint("TOPLEFT", layer, ax, ay); l.o:SetEndPoint("TOPLEFT", layer, bx, by)
                l.c:SetStartPoint("TOPLEFT", layer, ax, ay); l.c:SetEndPoint("TOPLEFT", layer, bx, by)
                l.o:SetColorTexture(0, 0, 0, 0.7 * p.a)
                l.c:SetColorTexture(c[1], c[2], c[3], p.a)
                l.o:Show(); l.c:Show()
            end
        end
    end
    for i = used + 1, st.shown do st.lines[i].o:Hide(); st.lines[i].c:Hide() end
    for i = nd + 1, st.nDisc do st.discs[i]:Hide() end
    st.shown, st.nDisc, st.scale = used, nd, sc
    st.drawn = true
    HeroLine()
end

-- The route moves on to its next leg, as Shortest Path's journey moves on a step: at the end of the
-- walk under way (arrived at the flight master, the dock, the spot to cast from), on boarding a
-- flight (the legs before it dropped), and on landing (the flight dropped, and the route asked for
-- again from where the hero is).
local function Advance(kind)
    local w = W.walk
    if not (w and w.legs and #w.legs > 1) then return end
    if kind == "board" then
        local k
        for i = 1, math.min(#w.legs, 3) do if w.legs[i].mode == "flight" then k = i; break end end
        if not k then return end
        for _ = 1, k - 1 do table.remove(w.legs, 1) end
    elseif kind == "landed" then
        if w.legs[1].mode ~= "flight" then return end
        table.remove(w.legs, 1)
    else
        table.remove(w.legs, 1)
    end
    Lead(w)
    Shapes(); Draw()
end

-- boarding and landing: the game says only that control was lost or regained, so it looks a moment
-- later whether the hero is on a flight
local function TaxiCheck()
    local onTaxi = OnTaxi()
    if onTaxi and not st.onTaxi then
        st.onTaxi = true
        Advance("board")
        HeroLine()
    elseif not onTaxi and st.onTaxi then
        st.onTaxi = false
        Advance("landed")
        W.askedAt, W.failKey = -1e9, nil
        st.wantWalk = st.lead and st.lead.spot or st.spots[1]
        Ask()
    end
end

-- The one thing this plugin moves as the hero goes: a line from the hero to where the way goes on
-- (the walk point the hero has reached, when more than CONNECT off the walk; the start of a first
-- flight or teleport; the target itself, for a straight way). Two calls per update.
function HeroLine()
    local L, M = st.lead, Map()
    local l = st.heroLine
    local view, layer, sc
    if M then view, layer, sc = M.View() end    -- (not "M and M.View()": and/or keep one value)
    if not (L and view and sc and st.frame and On(CAT_PATH)) or st.onTaxi then
        if l then l.o:Hide(); l.c:Hide() end
        return
    end
    local hx, hy = M.Hero()
    local tx, ty
    if hx and L.w and L.w.pts then
        local j = L.w.prog
        tx, ty = L.w.pts[2 * j - 1], L.w.pts[2 * j]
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
    if st.heroless and #st.spots > 0 then Shapes(); Draw() end
    local L = st.lead
    if L and (not st.hx or ((hx - st.hx) ^ 2 + (hy - st.hy) ^ 2) * sc * sc >= MOVED * MOVED) then
        st.hx, st.hy = hx, hy
        local w = L.w
        if w and w.pts then
            Progress(w, hx, hy)
            if w.off > OFF and not st.onTaxi then st.wantWalk = L.spot end
            if w.prog >= #w.pts / 2 and w.off < CONNECT and #w.legs > 1 then
                Advance("arrived")          -- (at the walk's end: on to the next leg)
                return
            end
            if w.prog > w.cut then
                w.cut = w.prog              -- (the walked part cut off, for each point passed: the route handed on again)
                Show()
            end
        elseif w and not st.onTaxi then
            w.off = sqrt((L.x - hx) ^ 2 + (L.y - hy) ^ 2)
            if w.off > OFF then st.wantWalk = L.spot end
        end
        HeroLine()
    end
    if st.wantWalk then Ask() end
end

---------------------------------------------------------------------------
-- Hooking up, once both addons are there
---------------------------------------------------------------------------
local function Redraw(scale)
    if scale ~= st.scale then
        Draw()
        -- (CloudeMap_ShortestPath re-places another plugin's route on a zoom only while it has a
        -- journey of its own: handed on again here, so it follows the zoom without one too)
        if st.shownRoute then Show() end
    end
end
function Refresh() Shapes(); Draw(); if st.route then AskLeg() end end

local function Status()
    local n = 0
    for _, f in ipairs(AllPins()) do if Shown(f) then n = n + 1 end end
    local walk
    if not CMSP() then walk = "straight (CloudeMap: Shortest Path is not loaded)"
    elseif not SPF() then walk = "straight (Shortest Path Forever is not loaded)"
    elseif W.walk then
        local modes = {}
        for _, leg in ipairs(W.walk.legs) do modes[#modes + 1] = tostring(leg.mode) end
        local t = W.walk.seconds and (" %d:%02d"):format(floor(W.walk.seconds / 60), floor(W.walk.seconds % 60)) or ""
        walk = ("Shortest Path's %s from %s, drawn by CloudeMap: Shortest Path: %s%s%s"):format(W.walk.planned and "route" or "walk",
            W.from or "you", table.concat(modes, " > "), t, W.pending and ", asking again" or "")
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
        if id == CAT_PATH then Shapes(); Draw(); Ask()
        elseif id == CAT_AREA then Draw() end
    end)
    M.Status(Status)
    st.hooked = true
    Read()
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "QUEST_LOG_UPDATE",
    "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS", "PLAYER_LEVEL_UP",
    "PLAYER_REGEN_ENABLED",              -- (out of combat: Shortest Path answers again)
    "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED" }) do    -- (boarding and landing a flight)
    pcall(f.RegisterEvent, f, e)
end
f:SetScript("OnEvent", function(_, e)
    if e == "PLAYER_LOGIN" then pcall(Hook) return end
    if not st.hooked then return end
    if e == "PLAYER_CONTROL_LOST" or e == "PLAYER_CONTROL_GAINED" then
        if C_Timer and C_Timer.After then C_Timer.After(0.5, function() pcall(TaxiCheck) end) else pcall(TaxiCheck) end
        return
    end
    Later()
end)
ns.Read, ns.Status, ns.Deepest = Read, Status, Deepest
