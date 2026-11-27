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
local ACCENT = { 0, 0.69, 0.81 }        -- FlowUp's default accent
local MIN_PIN = 16
local SEGS = 48                         -- segments of an area's outline
local AREA_A, RING_A = 0.13, 0.8
local LATER_A = 0.45                    -- the legs between the other targets recede
local HERO_EVERY = 0.2                  -- while CloudeMap is shown: how often the hero's end is checked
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
        end
        return
    end
    local s = pin.spot.s
    tt:SetOwner(btn, "ANCHOR_RIGHT")
    tt:AddLine("FlowUp", ACCENT[1], ACCENT[2], ACCENT[3])
    local text = not Secret(s.plain) and type(s.plain) == "string" and s.plain or "Guide target"
    tt:AddLine(text, 1, 1, 1, true)
    tt:Show()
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

local function Poly(alpha, width, closed)
    local p = { a = alpha, w = width }
    st.polys[#st.polys + 1] = p
    return p
end

local function Shapes()
    st.polys, st.areas, st.heroPoly = {}, {}, nil
    local M = Map()
    if not M then return end
    local pts = {}
    for _, sp in ipairs(st.spots) do
        local cx, cy = M.ToCanvas(sp.m, sp.x / 100, sp.y / 100)
        if cx then
            pts[#pts + 1] = { cx, cy, sp }
            local y = sp.r and sp.r > 0 and Yards(sp.m)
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
    if hx and not InInstance() and (not here or not there or here == there) then
        local p = Poly(1, 2.5)
        p[1], p[2], p[3], p[4] = hx, hy, first[1], first[2]
        p.hero = true
        st.heroPoly = p
    end
    if #order > 1 then
        local p = Poly(LATER_A, 2)
        for _, q in ipairs(order) do p[#p + 1] = q[1]; p[#p + 1] = q[2] end
    end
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

local Tick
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
    local r, g, b = ACCENT[1], ACCENT[2], ACCENT[3]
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
    for _, p in ipairs(st.polys) do
        local w = p.w
        if (p.area and areasOn) or (not p.area and pathOn) then
            for i = 1, #p - 3, 2 do
                used = used + 1
                local l = Line(used)
                local ax, ay, bx, by = p[i] * sc, -p[i + 1] * sc, p[i + 2] * sc, -p[i + 3] * sc
                l.o:SetThickness(w * 2); l.c:SetThickness(w)
                l.o:SetStartPoint("TOPLEFT", layer, ax, ay); l.o:SetEndPoint("TOPLEFT", layer, bx, by)
                l.c:SetStartPoint("TOPLEFT", layer, ax, ay); l.c:SetEndPoint("TOPLEFT", layer, bx, by)
                l.o:SetColorTexture(0, 0, 0, 0.7 * p.a)
                l.c:SetColorTexture(r, g, b, p.a)
                l.o:Show(); l.c:Show()
            end
        end
    end
    for i = used + 1, st.shown do st.lines[i].o:Hide(); st.lines[i].c:Hide() end
    for i = nd + 1, st.nDisc do st.discs[i]:Hide() end
    st.shown, st.nDisc, st.scale = used, nd, sc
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
        pins[#pins + 1] = { map = sp.m, x = sp.x / 100, y = sp.y / 100, atlas = icon.atlas, texture = icon.texture,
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
    if sig ~= st.sig then
        st.sig = sig
        Publish()
    end
    Shapes()
    Draw()
    local hx, hy = Map().Hero()
    st.hx, st.hy = hx, hy
    st.rx, st.ry = hx, hy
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
        return
    end
    if st.heroPoly and (not st.hx or ((hx - st.hx) ^ 2 + (hy - st.hy) ^ 2) * sc * sc >= MOVED * MOVED) then
        st.hx, st.hy = hx, hy
        st.heroPoly[1], st.heroPoly[2] = hx, hy
        Draw()
    end
end

---------------------------------------------------------------------------
-- Hooking up, once both addons are there
---------------------------------------------------------------------------
local function Redraw(scale)
    if scale ~= st.scale then Shapes(); Draw() end
end

local function Status()
    local n = 0
    for _, f in ipairs(AllPins()) do if Shown(f) then n = n + 1 end end
    return ("FlowUp: %d targets, step from %s, %d FlowUp minimap pins shown, %d lines, %d reads"):format(
        #st.spots, st.src, n, st.shown or 0, st.reads)
end

local function Hook()
    local cm, M = CM(), Map()
    if st.hooked or not (cm and M and M.version >= 1) then return end
    cm.RegisterCategory(CAT, { name = "FlowUp: guide targets", addon = "FlowUp", order = 440, minScale = 0,
        size = 22, minSize = MIN_PIN, always = true, texture = OWN_PIN })
    M.OnRedraw(Redraw)
    cm.RegisterCategory(CAT_AREA, { name = "FlowUp: target areas", addon = "FlowUp", order = 441, noCount = true })
    cm.RegisterCategory(CAT_PATH, { name = "FlowUp: way to the targets", addon = "FlowUp", order = 442, noCount = true })
    M.OnToggle(function(id) if id == CAT_AREA or id == CAT_PATH then Draw() end end)
    M.Status(Status)
    st.hooked = true
    Read()
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "QUEST_LOG_UPDATE",
    "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS", "PLAYER_LEVEL_UP" }) do
    pcall(f.RegisterEvent, f, e)
end
f:SetScript("OnEvent", function(_, e)
    if e == "PLAYER_LOGIN" then pcall(Hook) return end
    if st.hooked then Later() end
end)
ns.Read, ns.Status = Read, Status
