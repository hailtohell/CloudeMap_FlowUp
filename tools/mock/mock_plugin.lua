-- Minimal WoW API mock to smoke-test CloudeMap outside the game.
-- Usage: lua mock.lua <addon dir> <variant>   (variant: "yx" = world pos vec.x is the vertical axis)
local dir, variant = ...
variant = variant or "xy"

pu, pv = 0.5, 0.5
apiMode = os.getenv('MOCK_API') or 'full'
unitFirstIsVecY = (os.getenv('MOCK_UNIT') or 'b') == 'a'
local out = {}
function print(...) local t = {} for i = 1, select("#", ...) do t[#t+1] = tostring((select(i, ...))) end out[#out+1] = table.concat(t, " ") end

-- generic frame / texture object -------------------------------------------------
local Obj = {}
Obj.__index = function(t, k)
    if Obj[k] then return Obj[k] end
    return function() end            -- every unknown method is a no-op
end
local created = { frames = 0, textures = 0 }
local function new(kind)
    local o = setmetatable({ kind = kind, w = 0, h = 0, shown = true, scripts = {}, points = {}, scale = 1 }, Obj)
    return o
end
function Obj:SetSize(w, h) self.w, self.h = w, h; if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, w, h) end end
function Obj:SetWidth(w) self.w = w end
function Obj:SetHeight(h) self.h = h end
function Obj:GetSize() return self.w, self.h end
function Obj:GetWidth() return self.w end
function Obj:GetHeight() return self.h end
function Obj:Show() self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
function Obj:Hide() self.shown = false end
function Obj:IsShown() return self.shown end
function Obj:SetScript(n, f) self.scripts[n] = f end
function Obj:SetPoint(...) self.points[#self.points + 1] = { ... } end
function Obj:ClearAllPoints() self.points = {} end
function Obj:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
function Obj:SetScale(s) self.scale = s end
function Obj:GetEffectiveScale() return 1 end
function Obj:GetLeft() return 100 end
function Obj:GetTop() return 500 end
function Obj:GetRect() return 100, 100, self.w, self.h end
function Obj:IsMouseOver() return true end
function Obj:GetFrameLevel() return 1 end
function Obj:SetTexture(t) self.tex = t end
function Obj:SetGradient(o, a, b) self.grad = { o, a.a, b.a } end
function Obj:SetAlpha(a) self.alpha = a end
function Obj:SetRotation(r) self.rot = r end
function Obj:SetVertexColor(r,g,b,a) self.vc = {r,g,b,a} end
allTex = {}
function Obj:CreateTexture() created.textures = created.textures + 1; local t = new("tex"); allTex[#allTex+1] = t; return t end
function Obj:SetDrawLayer(l, sub) self.sub = sub end
function Obj:SetTexCoord(a,b,c,d) self.tc = {a,b,c,d} end
allFS = {}
function Obj:CreateFontString() local f = new("fs"); allFS[#allFS+1] = f; return f end
function Obj:SetFormattedText(fmt, ...) self.text = string.format(fmt, ...) end
function Obj:SetText(t) self.text = t end
function Obj:GetEffectiveAlpha() return 1 end

local allFrames = {}
function CreateFrame(kind, name, parent, template)
    created.frames = created.frames + 1
    local o = new("frame")
    o.parent = parent
    allFrames[#allFrames + 1] = o
    if name then _G[name] = o end
    return o
end
UIParent = new("frame"); UIParent.w, UIParent.h = 1920, 1080
function GetCursorPosition() return curX or 300, curY or 300 end
UISpecialFrames = {}
SlashCmdList = {}
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a } end
function CreateVector2D(x, y) return { x = x, y = y } end
Enum = { UIMapType = { Continent = 2, Zone = 3 } }
function debugstack() return "" end

-- fake map data -------------------------------------------------------------------
local CWc, CHc = 4096, 2731
local conts = {
    [1414] = { inst = 1, name = "Kalimdor",         rect = { -761 / CWc, (-761 + 3359) / CWc, 185 / CHc, (185 + 2240) / CHc }, hx = { 19200, -19200 }, vy = { 12800, -12800 } },
    [1415] = { inst = 0, name = "Eastern Kingdoms", rect = { 1522 / CWc, (1522 + 3226) / CWc, 223 / CHc, (223 + 2151) / CHc }, hx = { 19200, -19200 }, vy = { 12800, -12800 } },
}
local zones = {}  -- zone mapID -> {parent, l,r,t,b}
local zid = 1500
local pids = {} for pid in pairs(conts) do pids[#pids+1] = pid end table.sort(pids)
for _, pid in ipairs(pids) do
    local c = conts[pid]
    c.zones = {}
    for i = 0, 23 do
        zid = zid + 1
        local col, row = i % 6, math.floor(i / 6)
        local l = 0.25 + col * 0.08
        local t = 0.1 + row * 0.2
        zones[zid] = { parent = pid, l = l, r = l + 0.14, t = t, b = t + 0.22 }
        c.zones[#c.zones + 1] = { mapID = zid }
    end
end
zones[1530] = zones[1530]  -- city sample
local cityId = 1453; zones[cityId] = { parent = 1415, l = 0.34, r = 0.39, t = 0.15, b = 0.18 }
conts[1415].zones[#conts[1415].zones + 1] = { mapID = cityId }

local function layers() return { [1] = { [1] = { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } } end
C_Map = {
    GetFallbackWorldMapID = function() return 947 end,
    GetMapInfo = function(id)
        local parent = 947
        if zones[id] then parent = zones[id].parent end
        if id == 947 then parent = 946 end
        return { name = (conts[id] and conts[id].name) or ("Map" .. id), mapID = id, parentMapID = parent }
    end,
    GetMapArtLayers = layers,
    GetMapArtLayerTextures = function(id, layer)
        local t = {} for i = 1, 12 do t[i] = id * 100 + i end return { t }
    end,
    GetMapChildrenInfo = function(id, mtype, all)
        if id == 947 then local r = {} for k in pairs(conts) do r[#r + 1] = { mapID = k } end table.sort(r, function(a, b) return a.mapID < b.mapID end) return r end
        if conts[id] then return conts[id].zones end
        return {}
    end,
    GetMapRectOnMap = function(child, parent)
        if parent == 947 then local r = conts[child].rect return r[1], r[2], r[3], r[4] end
        local z = zones[child]; return z.l, z.r, z.t, z.b
    end,
    GetWorldPosFromMapPos = function(id, v)
        local c = conts[id]
        local h = c.hx[1] + (c.hx[2] - c.hx[1]) * v.x        -- west axis, larger at left
        local vv = c.vy[1] + (c.vy[2] - c.vy[1]) * v.y       -- north axis, larger at top
        if variant == "yx" then return c.inst, { x = vv, y = h } end
        return c.inst, { x = h, y = vv }
    end,
    GetMapArtID = function(id)
        if not zones[id] then return nil end
        local ids = { 1194, 1200, 1202, 1205, 1206 }
        return ids[(id % #ids) + 1]
    end,
    GetBestMapForUnit = function() if os.getenv('MOCK_CITY') then return 1453 end return 1501 end,
    GetPlayerMapPosition = function(id)
        if apiMode == "unit" then return nil end
        return { GetXY = function() if os.getenv('MOCK_CITY') and id == 1453 then return 0.5, 0.5 end if id == 1501 then return pu, pv end return 0, 0 end }
    end,
}

C_TaxiMap = { GetTaxiNodesForMap = function(id)
    if id == 1415 then return { { nodeID = 1, name = "Stormwind", position = { x = 0.4, y = 0.5 }, faction = 1 }, { nodeID = 2, name = "Ironforge", position = { x = 0.45, y = 0.4 } } } end
    if id == 1414 then return { { nodeID = 3, name = "Orgrimmar", position = { x = 0.32, y = 0.21 } } } end
    return {}
end }
C_EncounterJournal = { GetDungeonEntrancesForMap = function(id)
    if id == 1501 then return { { name = "Deadmines", position = { x = 0.5, y = 0.5 }, atlasName = "Dungeon", journalInstanceID = 63, description = "d" } } end
    return {}
end }
C_AreaPoiInfo = { GetAreaPOIForMap = function(id) if id == 1501 then return { 7 } end return {} end,
                  GetAreaPOIInfo = function(id, pid) return { name = "Town", position = { x = 0.3, y = 0.3 }, textureIndex = 5 } end }
Enum.FlightPathFaction = { Alliance = 1, Horde = 2 }
function UnitFactionGroup() return "Alliance" end
GameTooltip = setmetatable({}, { __index = function() return function() end end })
C_MapExplorationInfo = {
    GetExploredMapTextures = function(id)
        return { { textureWidth = 300, textureHeight = 200, offsetX = 100, offsetY = 150, fileDataIDs = { 1, 2, 3, 4 } },
                 { textureWidth = 128, textureHeight = 128, offsetX = 600, offsetY = 300, fileDataIDs = { 5 } },
                 { textureWidth = 128, textureHeight = 110, offsetX = 464, offsetY = 33, fileDataIDs = { 271427 } },
                 { textureWidth = 90, textureHeight = 90, offsetX = 10, offsetY = 10, isShownByMouseOver = true, fileDataIDs = { 9 } } }
    end,
}

-- player is at zone 1501 centre; zone rect is relative to its continent
function UnitPosition()
    local z = zones[1501]; local c = conts[1414]
    local u = z.l + (z.r - z.l) * pu
    local v = z.t + (z.b - z.t) * pv
    local h = c.hx[1] + (c.hx[2] - c.hx[1]) * u
    local vv = c.vy[1] + (c.vy[2] - c.vy[1]) * v
    local vecx, vecy = h, vv
    if variant == "yx" then vecx, vecy = vv, h end
    if unitFirstIsVecY then return vecy, vecx, 0, 1 end
    return vecx, vecy, 0, 1
end
function GetPlayerFacing() return 1.0 end


-- bridge test doubles
local mockNow, tickers = 100, {}
function GetTime() mockNow = mockNow + 0.7 return mockNow end
function hooksecurefunc(t, k, fn) local o = t[k]; t[k] = function(...) local a, b, c = o(...); fn(...); return a, b, c end end
C_Timer = C_Timer or {}
C_Timer.NewTicker = function(_, fn) tickers[#tickers + 1] = fn end
local fakeTex = { GetTexture = function() return "Interface\\Foo" end, GetTexCoord = function() return 0,0,0,1,1,0,1,1 end,
                  GetVertexColor = function() return 1,1,1,1 end, GetAtlas = function() return nil end }
local entered = 0
local function fakeIcon() return { texture = fakeTex, GetWidth = function() return 16 end, GetScale = function() return 1 end,
    GetScript = function(_, n) if n == "OnEnter" then return function() entered = entered + 1 end end end } end
local hbdp = { worldmapPinRegistry = {} }
function hbdp:AddWorldMapIconMap(ref, icon, m, x, y) self.worldmapPinRegistry[ref] = self.worldmapPinRegistry[ref] or {}; self.worldmapPinRegistry[ref][icon] = { uiMapID = m } end
function hbdp:RemoveWorldMapIcon(ref, icon) self.worldmapPinRegistry[ref][icon] = nil end
C_Map.GetMapInfoAtPosition = function(m, x, y) return { mapID = 1501 } end
LibStub = setmetatable({ libs = { ["HereBeDragons-Pins-2.0"] = hbdp } }, { __call = function() return nil end })
local preIcon = fakeIcon(); preIcon.UiMapID, preIcon.x, preIcon.y = 1501, 40, 40
hbdp.worldmapPinRegistry["TomTom"] = { [preIcon] = { uiMapID = 1501 } }
local hnEntered = 0
HandyNotes = { plugins = { Treasures = {
    GetNodes2 = function(self, mapID) local done = mapID ~= 1501
        return function() if not done then done = true return 45005500, nil, { icon = "Interface\\Bar", tCoordLeft = 0, tCoordRight = 1, tCoordTop = 0, tCoordBottom = 1 }, 1.5, 1 end end end,
    OnEnter = function() hnEntered = hnEntered + 1 end } }, db = { profile = { enabledPlugins = {} } } }


Questie = {}
local qtex = { GetTexture = function() return "Interface\\AddOns\\Questie\\Icons\\available.blp" end }
QFrame1 = { x = 50, y = 50, UiMapID = 1501, texture = qtex, data = { Type = "available", Name = "Giver", QuestData = { Id = 5, name = "A Quest" } } }
QFrame2 = { x = 51, y = 51, UiMapID = 1501, texture = qtex, data = { Type = "monster", Name = "Boar", QuestData = { Id = 6, name = "Boars" }, ObjectiveData = { Description = "Slay 5" } } }
QFrame3 = { x = 52, y = 52, UiMapID = 1501, texture = qtex, hidden = true, data = { Type = "monster", QuestData = { Id = 7 } } }
QFrame4 = { x = 53, y = 53, UiMapID = 1501, texture = qtex, data = { Type = "manual", ManualTooltipData = { Title = "Mailbox", Body = {} } } }
QuestieLoader = { ImportModule = function(self, n)
    if n == "QuestieMap" then return { questIdFrames = { [5] = { "QFrame1" }, [6] = { "QFrame2", "QFrame3" } }, manualFrames = { x = { [1] = { "QFrame4" } } } } end
    return {} end }

C_QuestLog = { GetNumQuestLogEntries = function() return 3 end,
    GetInfo = function(i) return ({ { isHeader = true }, { questID = 11 }, { questID = 12 } })[i] end,
    GetQuestsOnMap = function(m) if m == 1501 then return { { questID = 11, x = 0.4, y = 0.4 }, { questID = 12, x = 0.6, y = 0.6 } } end return {} end,
    GetSelectedQuest = function() return 11 end, GetTitleForQuestID = function(q) return "Quest " .. q end,
    GetQuestObjectives = function() return { { text = "0/3 Things", finished = false } } end }

GatherMate2 = { db_types = { "Herb Gathering", "Mining" }, nodeTextures = { ["Herb Gathering"] = { [1] = "Interface\\Herb" }, Mining = {} },
    GetNodesForZone = function(self, zone, t) local i = 0 return function() i = i + 1 if zone == 1501 and i <= 3 then return 5000 * i * 1000000 + 400000, 1 end end end,
    DecodeLoc = function(self, c) return math.floor(c / 1000000) / 100000, 0.4 end, GetNameForNode = function() return "Peacebloom" end }
Spy = { NearbyList = { Bob = 1 }, ActiveList = { Bob = 1 } }
SpyPerCharDB = { PlayerData = { Bob = { mapID = 1501, mapX = 0.3, mapY = 0.3, level = 30, class = "Mage" } }, KOSData = { Bob = 1 } }
strsplit = strsplit or function(d, str) local a, b = str:match("^(.-)" .. d .. "(.*)$") return a, b end
local rsActive, rsTips = false, 0
RSEntityPinMixin = {
    ShowOverlay = function(self)
        for pin in self:GetMap():EnumeratePinsByTemplate("RSOverlayTemplate") do if pin:GetEntityID() == 1 then return end end
        rsActive = true
        for _, c in ipairs({ "2100-2200", "2300-2400" }) do
            local x, y = strsplit("-", c)
            self:GetMap():AcquirePin("RSOverlayTemplate", tonumber(x) / 10000, tonumber(y) / 10000, 1, 0, 0, self.groupPin and self.POI or self, self.groupPin)
        end
    end,
    OnMouseEnter = function(self) rsTips = rsTips + 1; assert(self.POI.name == "Rare"); assert(self.Texture and self.ShowPingAnim) ; self.tooltip = {} end,
    OnMouseLeave = function(self) self.tooltip = nil end,
    OnMouseDown = function(self, button)
        if rsActive then
            for pin in self:GetMap():EnumeratePinsByTemplate("RSOverlayTemplate") do self:GetMap():RemovePin(pin) end
            rsActive = false
        else self:ShowOverlay() end
    end }
RareScannerDataProviderMixin = { RefreshAllData = function(self)
    self:GetMap():RemoveAllPinsByTemplate("RSEntityPinTemplate")
    local map = self:GetMap()
    if map:GetMapID() == 1501 then
        local pin = map:AcquirePin("RSEntityPinTemplate", { x = 2000, y = 2000, name = "Rare", entityID = 1, Texture = "Interface\\Rare" }, self)
        pin.ShowSearchAnim:Play()
        if rsActive then pin:ShowOverlay() end
    end
    if self:GetMap():GetMapFrame():IsShown() then error("should not be shown") end
end }
RS_TEST = function() return rsTips, rsActive end

-- lines, children, the minimap ------------------------------------------------------
function Obj:CreateLine() local l = new("line"); allLines = allLines or {}; allLines[#allLines+1] = l; return l end
function Obj:SetStartPoint(_, _, x, y) self.sp0 = {x, y} end
function Obj:SetEndPoint(_, _, x, y) self.ep0 = {x, y} end
function Obj:SetColorTexture(r, g, b, a) self.ct = {r, g, b, a} end
function Obj:GetChildren()
    local t = {}
    for _, f in ipairs(allFramesList) do if rawget(f, "parent") == self then t[#t+1] = f end end
    return unpack(t)
end
function Obj:GetScript(n) return self.scripts[n] end
function Obj:GetAtlas() return rawget(self, "atlas") end
function Obj:GetTexture() return rawget(self, "tex") end
function Obj:GetTexCoord() local c = rawget(self, "tc") or {0, 1, 0, 1}; return c[1], c[3], c[1], c[4], c[2], c[3], c[2], c[4] end
do  -- CreateFrame keeps a list we can see
    local CF = CreateFrame
    allFramesList = {}
    CreateFrame = function(...) local o = CF(...); allFramesList[#allFramesList+1] = o; return o end
end
Minimap = CreateFrame("Frame", nil, UIParent)
C_AddOns = { IsAddOnLoaded = function() return true end }
IsInInstance = function() return false end
Enum.UIMapType.Continent = 2
local GMI = C_Map.GetMapInfo
C_Map.GetMapInfo = function(id)
    local i = GMI(id)
    if id == 1414 or id == 1415 then i.mapType = 2 elseif id == 947 then i.mapType = 1 else i.mapType = 3 end
    return i
end
C_Map.GetWorldPosFromMapPos = function(id, v)
    -- zones: 2000 x 1300 yards; world x runs down the map, y across
    return 1, { x = -1300 * v.y, y = -2000 * v.x }
end
C_Map.GetMapWorldSize = function(id) if id == 1414 or id == 1415 then return 38400, 25600 end return 2000, 1300 end
local questDone = {}
C_QuestLog.IsQuestFlaggedCompleted = function(q) return questDone[q] or false end
C_QuestLog.IsComplete = function() return false end
C_Timer = C_Timer or {}
local laters = {}
C_Timer.After = function(_, fn) laters[#laters+1] = fn end
local function RunLaters() local l = laters; laters = {}; for _, fn in ipairs(l) do fn() end end

-- load CloudeMap as its TOC lists it ------------------------------------------------
local ns = {}
local toc = {}
for line in io.lines(dir .. "/CloudeMap.toc") do
    line = line:gsub("\r", "")
    if line:match("%.lua$") then toc[#toc+1] = line end
end
for _, name in ipairs(toc) do local f = assert(loadfile(dir .. "/" .. name)); f("CloudeMap", ns) end
FORCE = true                -- (most checks below want a rebuild on each event, as if the targets changed)
local function Fire(e, ...)
    if FORCE and PNS and PNS.state then PNS.state.sig = nil end
    for _, f in ipairs(allFramesList) do local sc = rawget(f, "scripts"); if sc and sc.OnEvent then pcall(sc.OnEvent, f, e, ...) end end
end
Fire("ADDON_LOADED", "CloudeMap")

-- FlowUp: its minimap pins, as MapPin.lua makes them --------------------------------
local ENTER, LEAVE = 0, 0
local function FlowUpPin(sp, shown)
    local b = CreateFrame("Frame", nil, Minimap)
    b.bg = b:CreateTexture(); b.ring = b:CreateTexture(); b.icon = b:CreateTexture(); b.glyph = b:CreateFontString()
    b.icon.tex = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"; b.icon.tc = { 0.1, 0.9, 0.1, 0.9 }
    b.sp, b.hover = sp, false
    b:SetScript("OnEnter", function(self) ENTER = ENTER + 1; self.hover = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); TIPOWNER = self end)
    b:SetScript("OnLeave", function(self) LEAVE = LEAVE + 1; self.hover = false end)
    if not shown then b:Hide() end
    return b
end
FlowUpDB = { opts = {} }
local step = { t = "K", plain = "Kill boars", g = {
    { m = 1501, x = 40, y = 40, r = 60, q = 100 },
    { m = 1501, x = 60, y = 55, q = 101, o = "kill" },
    { m = 1501, x = 60, y = 55, q = 101, o = "kill" },      -- a duplicate: one pin
    { m = 1502, x = 20, y = 70, q = 102 },
} }
local p1 = FlowUpPin({ s = step, tg = step.g[1], m = 1501, x = 40, y = 40, r = 60 }, true)
local stale = FlowUpPin({ s = { m = 1501, x = 1, y = 1 }, m = 1501, x = 1, y = 1 }, false)   -- an old one, hidden

-- Shortest Path Forever's walking API (2.7+): answers later, as its path queue does ------------
local walkCalls, walkQ, walkRefuse = {}, {}, nil
local walkFrom = {}
ShortestPathForever = { API = { version = 2, minor = 13,
    WalkPath = function(owner, from, to, cb)
        walkCalls[#walkCalls + 1] = owner
        walkFrom[#walkFrom + 1] = from == "player" and "player" or "place"
        if walkRefuse then return nil, walkRefuse end
        if from == "player" then
            if PLAYER_UNAVAILABLE then return nil, "unavailable" end
            local m = C_Map.GetBestMapForUnit("player")
            local pos = C_Map.GetPlayerMapPosition(m, "player")
            local x, y = pos.x, pos.y
            if x == nil then x, y = pos:GetXY() end
            from = { map = m, x = x, y = y }
        end
        local q = { owner = owner, cb = cb, from = from, to = to }
        for i = #walkQ, 1, -1 do if walkQ[i].owner == owner then table.remove(walkQ, i) end end   -- one per owner
        walkQ[#walkQ + 1] = q
        return function() for i = #walkQ, 1, -1 do if walkQ[i] == q then table.remove(walkQ, i) end end end
    end } }
local function RunWalks()
    for _ = 1, 20 do
        local q = table.remove(walkQ, 1)
        if not q then return end
        local w = {}
        for i = 0, 10 do   -- a bend, as a walk round a hill
            local t = i / 10
            w[#w + 1] = { map = q.from.map, x = q.from.x + (q.to.x - q.from.x) * t + 0.03 * math.sin(t * math.pi),
                          y = q.from.y + (q.to.y - q.from.y) * t }
        end
        local function cont(m) return (m >= 1501 and m <= 1524 or m == 1414) and 1 or 0 end
        if cont(q.from.map) ~= cont(q.to.map) then q.cb(nil, "outside") else q.cb({ waypoints = w, yards = 300, navVersion = "1.48.1" }) end
    end
end

-- CloudeMap_ShortestPath's interface (0.1.5): not loaded at first (the baseline); the checks below
-- put it in place. It keeps the last route handed to it per owner.
local SHOWN, SHOWS, HIDES = {}, 0, 0
local CMSP_FAKE = { version = 1,
    ShowRoute = function(owner, route, opts)
        SHOWS = SHOWS + 1
        SHOWN[owner] = { route = route, opts = opts }
        return true
    end,
    HideRoute = function(owner) HIDES = HIDES + 1; SHOWN[owner] = nil end }
local function Route() local r = SHOWN.CloudeMap_FlowUp; return r and r.route end
local function Modes()
    local r = Route()
    if not r then return "-" end
    local t = {}
    for _, leg in ipairs(r.legs) do t[#t + 1] = leg.mode .. (leg.waypoints and ("(" .. #leg.waypoints .. ")") or "") end
    return table.concat(t, " ")
end

-- the plugin --------------------------------------------------------------------------
PNS = {}
for _, n in ipairs({ "FlowUp.lua" }) do local f = assert(loadfile(os.getenv("PLUGIN_DIR") .. "/" .. n)); f("CloudeMap_FlowUp", PNS) end
Fire("PLAYER_LOGIN")
local view
for _, f in ipairs(allFramesList) do if f.scripts.OnUpdate and f.scripts.OnMouseWheel then view = f end end
assert(view, "no map view")
local function frames(n, dt) for i = 1, n do view.scripts.OnUpdate(view, dt or 0.1) end end
SlashCmdList.CLOUDEMAP("reset"); frames(3)
SlashCmdList.CLOUDEMAP("me"); frames(5)
local function Ticks(n) local tick = PNS.state.frame; for i = 1, n do tick.scripts.OnUpdate(tick, 0.25) end end
local function Lines()
    local n, hero = 0, nil
    for _, l in ipairs(allLines or {}) do if rawget(l, "shown") and rawget(l, "sp0") then n = n + 1 end end
    return n
end
local C = CloudeMap.cats.flowup
local function Pins() return C and #C.pins or -1 end
print("category registered: " .. tostring(C ~= nil) .. " | always " .. tostring(C and C.always) .. " | minSize " .. tostring(C and C.minSize))
PNS.Read(); Ticks(2)
print(("targets %d (want 3: one dup, none done) | lines %d | areas %d"):format(Pins(), Lines(), #(PNS.state.areas or {})))
local first = C.pins[1]
print(("first pin: map %s %.2f %.2f tex %s | second (a kill target) %s"):format(first.map, first.x, first.y, tostring(first.texture), tostring(C.pins[2].texture)))
print("hero line: " .. tostring(PNS.state.lead ~= nil))

-- tooltips: FlowUp's own, then a target FlowUp has no pin for
first.onEnter(view, first); first.onLeave(view, first)
print(("tooltip via FlowUp's pin: enter %d leave %d, owner was its pin %s"):format(ENTER, LEAVE, tostring(TIPOWNER == p1)))
local other = C.pins[#C.pins]; other.onEnter(view, other); other.onLeave(view, other)
print(("other target (same step): enter %d"):format(ENTER))

-- the hero walks: the line follows; a long walk reads FlowUp again
local r0 = PNS.state.reads
local function HeroEnd() local l = PNS.state.heroLine; return l and rawget(l.c, "shown") and l.c.sp0 and l.c.sp0[1] end
local h0 = HeroEnd()
pu, pv = 0.503, 0.5; frames(2); Ticks(3)
local h1 = HeroEnd()
print(("short walk: hero end moved %s, reads +%d"):format(tostring(h0 ~= h1), PNS.state.reads - r0))
pu, pv = 0.9, 0.9; frames(2); Ticks(10)
print(("long walk: reads +%d"):format(PNS.state.reads - r0))

-- a group target is done: its pin goes
questDone[101] = true
Fire("QUEST_TURNED_IN"); RunLaters(); frames(1)
print(("after quest 101 handed in: targets %d"):format(Pins()))

-- FlowUp moves on: a new step, one target, no group
local step2 = { t = "T", plain = "Hand in", m = 1503, x = 50, y = 50 }
p1.sp = { s = step2, m = 1503, x = 50, y = 50 }
Fire("QUEST_LOG_UPDATE"); RunLaters()
print(("new step: targets %d at %.2f,%.2f | lines %d | areas %d"):format(Pins(), C.pins[1].x, C.pins[1].y, Lines(), #PNS.state.areas))

-- the target is on another continent: FlowUp shows no pin, the step is kept
local GMI2 = C_Map.GetMapInfo
step2.m = 1530
p1.sp = { s = step2, m = 1530, x = 50, y = 50 }; Fire("QUEST_LOG_UPDATE"); RunLaters()
p1:Hide(); Fire("QUEST_LOG_UPDATE"); RunLaters()
print(("pin hidden, target %s: targets %d | %s"):format("on 1530 (other continent)", Pins(), PNS.state.src))
local hl = PNS.state.lead ~= nil
print("hero line across continents (want false): " .. tostring(hl))
-- the same with the target on our continent: FlowUp would show it, so it is gone
step2.m = 1501
Fire("QUEST_LOG_UPDATE"); RunLaters()
print(("target on our continent, no FlowUp pin: targets %d | %s"):format(Pins(), PNS.state.src))

-- FlowUp's own map pin off
p1:Show(); p1.sp = { s = step, tg = step.g[1], m = 1501, x = 40, y = 40, r = 60 }
FlowUpDB.opts.mapPin = false; Fire("QUEST_LOG_UPDATE"); RunLaters()
print(("FlowUp pin option off: targets %d | %s"):format(Pins(), PNS.state.src))
FlowUpDB.opts.mapPin = nil; Fire("QUEST_LOG_UPDATE"); RunLaters()

-- a /way waypoint (FlowUp 1.2.22+): right-click on our pin runs /fway clear
do
    local way = { m = 1501, x = 70, y = 30, plain = "Camp", way = true }
    local menu = 0
    p1.sp = { s = way, m = 1501, x = 70, y = 30 }
    SlashCmdList.FLOWUPWAY = function(msg) if msg == "clear" then menu = menu + 1; p1:Hide() end end
    p1.icon.tex, p1.icon.tc = "Interface\\AddOns\\FlowUp\\Media\\logo", { 0, 1, 0, 1 }   -- FlowUp paints its logo on a /way pin
    Fire("QUEST_LOG_UPDATE"); RunLaters()
    local wp = C.pins[1]
    print(("way pin icon (FlowUp's logo must not be copied): %s | category default %s"):format(tostring(wp.texture), tostring(C.texture)))
    wp.onClick(wp, "LeftButton"); wp.onClick(wp, "RightButton")
    print(("way pin: targets %d, left click menus %s, right click clears %d"):format(Pins(), "0", menu))
    RunLaters()                                               -- the read after the click
    print(("way removed: targets %d | %s"):format(Pins(), PNS.state.src))
    local step3 = { t = "K", plain = "Kill", m = 1501, x = 45, y = 45 }
    p1.sp = { s = step3, m = 1501, x = 45, y = 45 }; p1:Show()
    menu = 0
    Fire("QUEST_LOG_UPDATE"); RunLaters()
    local sp3 = C.pins[1]; sp3.onClick(sp3, "RightButton")
    print(("guide step right click (want 0 clears): %d"):format(menu))
    p1.icon.tex, p1.icon.tc = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", { 0.1, 0.9, 0.1, 0.9 }
    p1.sp = { s = step, tg = step.g[1], m = 1501, x = 40, y = 40, r = 60 }; Fire("QUEST_LOG_UPDATE"); RunLaters()
    print("back on the guide step, icon: " .. tostring(C.pins[1].texture) .. " | hand-in step: " .. tostring((function()
        p1.sp = { s = { t = "T", m = 1501, x = 45, y = 45 }, m = 1501, x = 45, y = 45 }; Fire("QUEST_LOG_UPDATE"); RunLaters()
        local t = C.pins[1].texture
        p1.sp = { s = { t = "K", ev = "taxi", m = 1501, x = 46, y = 45 }, m = 1501, x = 46, y = 45 }; Fire("QUEST_LOG_UPDATE"); RunLaters()
        local a = C.pins[1].atlas
        p1.sp = { s = step, tg = step.g[1], m = 1501, x = 40, y = 40, r = 60 }; Fire("QUEST_LOG_UPDATE"); RunLaters()
        return t .. " | taxi step atlas: " .. tostring(a) end)()))
end

-- the baseline: Shortest Path Forever loaded, CloudeMap_ShortestPath not; nothing is asked of Shortest Path
do
    pu, pv = 0.5, 0.5; frames(2)
    p1:Show(); p1.sp = { s = step, tg = step.g[1], m = 1501, x = 40, y = 40, r = 60 }
    questDone[101] = false
    walkQ = {}; walkCalls = {}
    Fire("QUEST_LOG_UPDATE"); RunLaters(); Ticks(3); RunWalks()
    local straight = 0
    for _, q in ipairs(PNS.state.polys) do if not q.area then straight = straight + 1 end end
    print(("baseline: SP asks %d (want 0), straight legs %d, hero line to the target %s, route shown %s | %s"):format(
        #walkCalls, straight, tostring(PNS.state.lead and PNS.state.lead.straight or false), tostring(Route() ~= nil), PNS.Status():match("way: [^,]*")))
end

-- with CloudeMap_ShortestPath: Shortest Path's walk, handed to it
CloudeMap_ShortestPath = CMSP_FAKE
do
    walkQ = {}; walkCalls = {}
    PNS.state.walks.askedAt = -1e9
    Fire("QUEST_LOG_UPDATE"); RunLaters()
    print(("before the answer: asks %s, route shown %s"):format(table.concat(walkCalls, ","), tostring(Route() ~= nil)))
    RunWalks(); RunWalks()
    local legs = 0 for _, l in pairs(PNS.state.walks.legs) do if l then legs = legs + 1 end end
    local r = SHOWN.CloudeMap_FlowUp
    print(("after: asks %s, legs walked %d, route %s, colour %s tint %s/%s later %s"):format(table.concat(walkCalls, ","), legs, Modes(),
        r and table.concat(r.opts.colour, "/") or "-", r and table.concat(r.opts.tint, "/") or "-", r and r.opts.tintBy or "-", r and r.opts.later or "-"))
    local straight = 0
    for _, q in ipairs(PNS.state.polys) do if not q.area then straight = straight + 1 end end
    print("our own straight legs with the route (want 0): " .. straight)
    print("STATUS " .. PNS.Status())
    -- walking along it: no new ask, the walked part cut; walking far off it: a new one
    walkCalls = {}
    local n0 = #Route().legs[1].waypoints
    Ticks(1)
    pu, pv = 0.5003, 0.4997; frames(2); Ticks(3)
    local w = PNS.state.walks.walk
    print(("along the way: asks %d, progress %d, off %.2f, first walk %d waypoints (was %d)"):format(#walkCalls, w and w.prog or -1, w and w.off or -1, #Route().legs[1].waypoints, n0))
    pu, pv = 0.5, 0.7; frames(2); PNS.state.walks.askedAt = -1e9; Ticks(3)
    print(("well off the way: asks %d (%s)"):format(#walkCalls, table.concat(walkCalls, ",")))
    RunWalks()
    -- in combat Shortest Path refuses: straight again, drawn here, and the route taken back
    walkRefuse = "combat"; walkCalls = {}
    PNS.state.walks.walk = nil; PNS.state.walks.askedAt = -1e9; PNS.state.walks.failKey = nil
    Fire("QUEST_LOG_UPDATE"); RunLaters()
    print(("in combat: route shown %s, straight lead %s | %s"):format(tostring(Route() ~= nil), tostring(PNS.state.lead and PNS.state.lead.straight or false), PNS.Status():match("way: [^,]*")))
    walkRefuse = nil; PNS.state.walks.askedAt = -1e9; PNS.state.walks.failKey = nil
    Fire("PLAYER_REGEN_ENABLED"); RunLaters(); RunWalks()
    print(("out of combat: route %s"):format(Modes()))
    -- the way switched off: taken back, nothing asked
    CloudeMap.SetEnabled("flowuppath", false); walkCalls = {}; PNS.state.walks.walk = nil; PNS.state.walks.askedAt = -1e9
    Fire("QUEST_LOG_UPDATE"); RunLaters()
    print(("way off: asks %d, route shown %s"):format(#walkCalls, tostring(Route() ~= nil)))
    CloudeMap.SetEnabled("flowuppath", true); RunLaters(); RunWalks()
    print(("way on again: route %s"):format(Modes()))
    -- Shortest Path Forever gone (CloudeMap_ShortestPath still there)
    local keep = ShortestPathForever; ShortestPathForever = nil
    PNS.state.walks.walk = nil; Fire("QUEST_LOG_UPDATE"); RunLaters()
    print(("without Shortest Path Forever: route shown %s | %s"):format(tostring(Route() ~= nil), PNS.Status():match("way: [^,]*")))
    ShortestPathForever = keep
    pu, pv = 0.5, 0.5; frames(2)
    PNS.state.walks.askedAt = -1e9; Fire("QUEST_LOG_UPDATE"); RunLaters(); RunWalks(); RunWalks()
end

-- API 2.13: the hero's walk starts at "player" (its floor); legs from places; older APIs from places
do
    walkFrom = {}; PNS.state.walks.walk = nil; PNS.state.walks.askedAt = -1e9; PNS.state.walks.failKey = nil
    Fire("QUEST_LOG_UPDATE"); RunLaters(); RunWalks()
    print(("2.13 hero walk from: %s | %s"):format(walkFrom[1] or "-", PNS.Status():match("way: [^,]*")))
    PLAYER_UNAVAILABLE = true; walkFrom = {}; PNS.state.walks.walk = nil; PNS.state.walks.askedAt = -1e9
    Fire("QUEST_LOG_UPDATE"); RunLaters(); RunWalks()
    print(("player unavailable: tried %s, walk %s"):format(table.concat(walkFrom, ","), tostring(PNS.state.walks.walk ~= nil)))
    PLAYER_UNAVAILABLE = nil
    ShortestPathForever.API.minor = 11; walkFrom = {}; PNS.state.walks.walk = nil; PNS.state.walks.askedAt = -1e9
    Fire("QUEST_LOG_UPDATE"); RunLaters(); RunWalks()
    print(("2.11 hero walk from: %s"):format(walkFrom[1] or "-"))
    ShortestPathForever.API.minor = 13
end

-- API 2.15: PlanRoute, the route a journey would take (walk, flight, teleport, walk)
do
    local planCalls, planQ = {}, {}
    local api = ShortestPathForever.API
    api.minor = 15
    api.PlanRoute = function(owner, from, to, cb)
        planCalls[#planCalls + 1] = owner .. ":" .. (from == "player" and "player" or "place")
        planQ[#planQ + 1] = function()
            cb({ seconds = 378, navVersion = "1.50.4", legs = {
                { mode = "walk", text = "Walk to the flight master", seconds = 40,
                  from = { map = 1501, x = 0.5, y = 0.5 }, to = { map = 1501, x = 0.52, y = 0.48 },
                  waypoints = { { map = 1501, x = 0.5, y = 0.5 }, { map = 1501, x = 0.51, y = 0.495 }, { map = 1501, x = 0.52, y = 0.48 } } },
                { mode = "flight", text = "Fly to the camp", seconds = 104,
                  from = { map = 1501, x = 0.52, y = 0.48 }, to = { map = 1503, x = 0.3, y = 0.3 } },
                { mode = "teleport", text = "Cast a teleport", seconds = 14,
                  from = { map = 1503, x = 0.3, y = 0.3 }, to = { map = 1503, x = 0.6, y = 0.6 } },
                { mode = "walk", text = "Walk to the target", seconds = 200,
                  from = { map = 1503, x = 0.6, y = 0.6 }, to = { map = to.map, x = to.x, y = to.y } },
            } })
        end
        return function() end
    end
    pu, pv = 0.5, 0.5; frames(2)
    walkCalls = {}; PNS.state.walks.walk = nil; PNS.state.walks.askedAt = -1e9; PNS.state.walks.failKey = nil
    Fire("QUEST_LOG_UPDATE"); RunLaters()
    for _, f in ipairs(planQ) do f() end; planQ = {}
    print(("2.15 route: asked %s, walk asks for the hero %d, handed on: %s"):format(table.concat(planCalls, ","),
        (function() local n = 0 for _, o in ipairs(walkCalls) do if o == "CloudeMap_FlowUp" then n = n + 1 end end return n end)(), Modes()))
    print("STATUS " .. PNS.Status():match("way: .-, %d+ legs"))
    -- the route's steps under FlowUp's tooltip
    local keepTT = GameTooltip
    local rec = { lines = {} }
    GameTooltip = setmetatable(rec, { __index = function(_, k)
        if k == "SetOwner" then return function(self, o) self.owner = o end end
        if k == "GetOwner" then return function(self) return self.owner end end
        if k == "IsShown" then return function() return true end end
        if k == "AddLine" then return function(self, t) self.lines[#self.lines + 1] = t end end
        if k == "AddDoubleLine" then return function(self, a, b) self.lines[#self.lines + 1] = a .. " / " .. b end end
        return function() end
    end })
    local tp
    for _, pin in ipairs(C.pins) do if PNS.state.walks.walk and PNS.state.walks.walk.key == pin.spot.m .. ":" .. pin.spot.x .. ":" .. pin.spot.y then tp = pin end end
    tp = tp or C.pins[1]
    tp.onEnter(view, tp); tp.onLeave(view, tp)
    GameTooltip = keepTT
    print("tooltip route lines: " .. table.concat(rec.lines, " | "))
    -- carried away (a flight): far off the first walk, so the route is asked for again
    planCalls = {}
    Ticks(1)
    pu, pv = 0.5, 0.7; frames(2); PNS.state.walks.askedAt = -1e9
    Ticks(3)
    print("after being carried off the route, asks: " .. table.concat(planCalls, ","))
    for _, f in ipairs(planQ) do f() end; planQ = {}
    api.PlanRoute, api.minor = nil, 13
    pu, pv = 0.5, 0.5; frames(2)
    PNS.state.walks.walk = nil; PNS.state.walks.askedAt = -1e9; Fire("QUEST_LOG_UPDATE"); RunLaters(); RunWalks()
end

-- a walk point inside a city CloudeMap draws bigger goes onto the city's own map (Ironforge in Dun Morogh)
do
    local GIP = C_Map.GetMapInfoAtPosition
    C_Map.GetMapInfoAtPosition = function(m, x, y)
        if m == 1415 and x >= 0.34 and x <= 0.39 and y >= 0.15 and y <= 0.18 then return { mapID = 1453 } end
        return { mapID = m }
    end
    local m, x, y = PNS.Deepest(1415, 0.365, 0.165)
    print(("city point: map %d at %.2f, %.2f (want 1453 at 0.50, 0.50)"):format(m, x, y))
    m, x, y = PNS.Deepest(1415, 0.5, 0.5)
    print(("outside the city: map %d at %.2f, %.2f (want 1415 at 0.50, 0.50)"):format(m, x, y))
    C_Map.GetMapInfoAtPosition = GIP
end

-- the cost of walking with a route on the map: no rebuild here; the route handed on once per walk
-- point passed; the hero's line moved
do
    FORCE = false
    local api = ShortestPathForever.API
    api.minor = 15
    local n = 40
    api.PlanRoute = function(owner, from, to, cb)
        local w = {}
        for i = 0, n do w[#w + 1] = { map = 1501, x = 0.5 + 0.1 * i / n, y = 0.5 } end
        cb({ seconds = 120, legs = { { mode = "walk", text = "Walk", seconds = 120, from = w[1], to = w[#w], waypoints = w } } })
        return function() end
    end
    pu, pv = 0.5, 0.5; frames(2)
    PNS.state.walks.walk = nil; PNS.state.walks.askedAt = -1e9; PNS.state.walks.failKey = nil; PNS.state.sig = nil
    Fire("QUEST_LOG_UPDATE"); RunLaters(); Ticks(1)
    local calls, shapes, shows0 = 0, 0, SHOWS
    local SP, SSP = Obj.SetPoint, Obj.SetStartPoint
    Obj.SetPoint = function(...) calls = calls + 1; return SP(...) end
    Obj.SetStartPoint = function(...) calls = calls + 1; return SSP(...) end
    local polysSeen = PNS.state.polys
    local steps = 25
    for i = 1, steps do
        pu = 0.5 + 0.1 * i / n
        frames(1); Ticks(1)
        if PNS.state.polys ~= polysSeen then shapes = shapes + 1; polysSeen = PNS.state.polys end
    end
    Obj.SetPoint, Obj.SetStartPoint = SP, SSP
    print(("walking %d ticks along a route: %d rebuilds (want 0), %d routes handed on, first walk now %d waypoints, %d of our frame calls (%.1f a tick)"):format(
        steps, shapes, SHOWS - shows0, #Route().legs[1].waypoints, calls, calls / steps))
    api.PlanRoute, api.minor = nil, 13
    pu, pv = 0.5, 0.5; frames(2)
    FORCE = true
    PNS.state.walks.walk = nil; PNS.state.walks.askedAt = -1e9; Fire("QUEST_LOG_UPDATE"); RunLaters(); RunWalks(); RunWalks()
end

-- a flight on the way: arriving at the flight master moves the route on to the flight, boarding hides
-- the hero's line and asks nothing, landing drops the flight and asks for the route again
do
    FORCE = false
    local api = ShortestPathForever.API
    api.minor = 15
    local asks = 0
    api.PlanRoute = function(owner, from, to, cb)
        asks = asks + 1
        local w = {}
        for i = 0, 10 do w[#w + 1] = { map = 1501, x = 0.5 + 0.02 * i / 10, y = 0.5 } end
        cb({ seconds = 200, legs = {
            { mode = "walk", text = "Walk to the flight master", seconds = 30, from = w[1], to = w[#w], waypoints = w },
            { mode = "flight", text = "Fly", seconds = 120, from = w[#w], to = { map = 1503, x = 0.3, y = 0.3 } },
            { mode = "walk", text = "Walk to the target", seconds = 50, from = { map = 1503, x = 0.3, y = 0.3 }, to = to } } })
        return function() end
    end
    local onTaxi = false
    UnitOnTaxi = function() return onTaxi end
    pu, pv = 0.5, 0.5; frames(2); Ticks(1)
    PNS.state.walks.walk = nil; PNS.state.walks.askedAt = -1e9; PNS.state.walks.failKey = nil; PNS.state.sig = nil
    Fire("QUEST_LOG_UPDATE"); RunLaters()
    print("flight route: " .. Modes())
    for i = 1, 10 do pu = 0.5 + 0.02 * i / 10; frames(1); Ticks(1) end
    print("at the flight master: " .. Modes())
    asks = 0
    onTaxi = true; Fire("PLAYER_CONTROL_LOST"); RunLaters()
    local hl = PNS.state.heroLine
    pu, pv = 0.6, 0.6; frames(2); PNS.state.walks.askedAt = -1e9; Ticks(3)
    print(("in flight: %s, hero line shown %s, asks %d (want 0)"):format(Modes(), tostring(hl and rawget(hl.c, "shown") or false), asks))
    onTaxi = false; Fire("PLAYER_CONTROL_GAINED"); RunLaters()
    print(("landed: %s, asks %d (want 1: the route again from here)"):format(Modes(), asks))
    UnitOnTaxi = nil
    api.PlanRoute, api.minor = nil, 13
    pu, pv = 0.5, 0.5; frames(2); Ticks(1)
    FORCE = true
    PNS.state.walks.walk = nil; PNS.state.walks.askedAt = -1e9; Fire("QUEST_LOG_UPDATE"); RunLaters(); RunWalks(); RunWalks()
end

-- zoom, toggle
local before, shows0 = Lines(), SHOWS
view.scripts.OnMouseWheel(view, 1); frames(3)
print(("zoom: lines %d (before %d) scale %s, route handed on again %s"):format(Lines(), before, tostring(PNS.state.scale), tostring(SHOWS > shows0)))
local function Discs() local n = 0 for _, d in ipairs(PNS.state.discs) do if rawget(d, "shown") then n = n + 1 end end return n end
print(("menu: %s | %s | %s"):format(CloudeMap.cats.flowup.name, tostring(CloudeMap.cats.flowupareas and CloudeMap.cats.flowupareas.name), tostring(CloudeMap.cats.flowuppath and CloudeMap.cats.flowuppath.name)))
print(("all on: lines %d discs %d pins %d route %s"):format(Lines(), Discs(), Pins(), Modes()))
CloudeMap.SetEnabled("flowupareas", false); frames(2)
print(("areas off: lines %d discs %d"):format(Lines(), Discs()))
CloudeMap.SetEnabled("flowuppath", false); frames(2)
print(("areas and path off: lines %d discs %d route shown %s"):format(Lines(), Discs(), tostring(Route() ~= nil)))
CloudeMap.SetEnabled("flowupareas", true); frames(2)
print(("path off only: lines %d (want 96: the ring) discs %d"):format(Lines(), Discs()))
CloudeMap.SetEnabled("flowuppath", true); CloudeMap.SetEnabled("flowup", false); frames(2)
print(("pins off: lines %d discs %d, pins drawn by CloudeMap %s, route %s"):format(Lines(), Discs(), tostring(CloudeMap.IsEnabled("flowup")), Modes()))
CloudeMap.SetEnabled("flowup", true); frames(2)
-- CloudeMap_ShortestPath gone again: straight
CloudeMap_ShortestPath = nil
Fire("QUEST_LOG_UPDATE"); RunLaters(); frames(2)
print(("without CloudeMap_ShortestPath again: straight lead %s | %s"):format(tostring(PNS.state.lead and PNS.state.lead.straight or false), PNS.Status():match("way: [^,]*")))
print("STATUS " .. tostring(ns.bridge.PluginStatus()))
for _, f in ipairs({ PNS.Read }) do local i = debug.getinfo(f, "uS"); print(("Read upvalues: %d"):format(i.nups)) end
for _, l in ipairs(out) do io.write(l, "\n") end
