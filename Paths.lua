-- CloudeMap_FlowUp | the shapes of a route's flights and ship legs, drawn as CloudeMap_ShortestPath
-- draws a journey's (its ShortestPath.lua 0.1.4: LegPath, Trace, Bridge, FlightPath), so FlowUp's
-- route and Shortest Path's journey look alike and lie side by side where they are the same.
-- Data: Transit.lua and Lanes.lua, copied from CloudeMap_ShortestPath (generated there from
-- Shortest Path Forever, GPL-3.0-or-later). Everything here returns flat canvas lists x1, y1, ...

local _, ns = ...

local BRIDGE_STEPS = 24
local FLIGHT_BOARDING = 3       -- seconds Shortest Path adds to a flight leg for boarding
local MAX_HOPS = 8               -- flight paths in one chain, at most

local function Map() local cm = rawget(_G, "CloudeMap"); return cm and cm.Map end
local function Canvas(place)
    if type(place) ~= "table" then return end
    local M = Map()
    if M then return M.ToCanvas(place.map, place.x, place.y) end
end
local function Dist(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

---------------------------------------------------------------------------
-- Ship paths: the transport's recorded path between the two calls nearest the leg's ends, its
-- continent jumps bridged over the sea (along the sea lanes where there are some)
---------------------------------------------------------------------------
local laneOf
local function Lanes(r)
    if not laneOf then
        laneOf = {}
        for id, route in pairs(ns.TRANSIT.routes) do laneOf[route] = ns.LANES and ns.LANES[id] or false end
    end
    return laneOf[r] or nil
end

local cvOf = {}                  -- (a route's points on the canvas, worked out once: ours, not the data's)
local function RoutePoints(r)
    if cvOf[r] then return cvOf[r] end
    local M, pts, cv, lanes = Map(), r[5], {}, Lanes(r)
    local n, skip, after = #pts / 4, {}, {}
    for _, lane in ipairs(lanes or {}) do
        after[lane[1]] = lane
        local k = lane[1] % n + 1
        while k ~= lane[2] do skip[k], k = true, k % n + 1 end
    end
    for k = 1, n do
        if not skip[k] then
            local i = k * 4 - 3
            local x, y = M.WorldToCanvas(pts[i], pts[i + 1], pts[i + 2])
            cv[#cv + 1] = { x = x, y = y, c = pts[i], t = pts[i + 3] }
            local lane = after[k]
            for q = 3, lane and #lane or 0, 3 do
                local lx, ly = M.WorldToCanvas(lane[q], lane[q + 1], lane[q + 2])
                cv[#cv + 1] = { x = lx, y = ly, c = lane[q], lane = true }
            end
        end
    end
    cvOf[r] = cv
    return cv
end

local function Bridge(poly, before, a, b, after)
    local dx, dy = b.x - a.x, b.y - a.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len == 0 then return end
    local function Dir(p, q)
        if not (p and q and p.x and q.x) then return dx / len, dy / len end
        local ux, uy = q.x - p.x, q.y - p.y
        local l = math.sqrt(ux * ux + uy * uy)
        if l == 0 then return dx / len, dy / len end
        return ux / l, uy / l
    end
    local ax, ay = Dir(before, a)
    local bx, by = Dir(b, after)
    local k = (a.lane and b.lane) and math.abs(dx) * 0.35 or len * 0.35
    local p1x, p1y = a.x + ax * k, a.y + ay * k
    local p2x, p2y = b.x - bx * k, b.y - by * k
    for i = 1, BRIDGE_STEPS do
        local t = i / BRIDGE_STEPS
        local u = 1 - t
        poly[#poly + 1] = u * u * u * a.x + 3 * u * u * t * p1x + 3 * u * t * t * p2x + t * t * t * b.x
        poly[#poly + 1] = u * u * u * a.y + 3 * u * u * t * p1y + 3 * u * t * t * p2y + t * t * t * b.y
    end
end

-- the route from path point i to j (going round) as flat lists, split where a point has no place
local function Trace(r, i, j)
    local cv = RoutePoints(r)
    local n = #cv
    if n < 2 then return {} end
    local out, cur, prev, prevAt = {}, nil, nil, nil
    local at, steps = i, 0
    while true do
        local p = cv[at]
        if p.x then
            if not cur then
                cur = { p.x, p.y }
                out[#out + 1] = cur
            elseif prev.c ~= p.c then
                Bridge(cur, cv[(prevAt - 2) % n + 1], prev, p, cv[at % n + 1])
            else
                cur[#cur + 1] = p.x
                cur[#cur + 1] = p.y
            end
            prev, prevAt = p, at
        else
            cur, prev = nil, nil
        end
        if steps > 0 and at == j then break end
        if steps > n then break end
        at, steps = at % n + 1, steps + 1
    end
    return out
end

local function StopPoint(r, arrive)
    for k, p in ipairs(RoutePoints(r)) do if p.t == arrive then return k end end
end

-- a boat or zeppelin leg along the ship's own path, as flat lists; nil when no route fits
function ns.ShipPath(leg)
    local data = ns.TRANSIT
    if not (data and (leg.mode == "boat" or leg.mode == "zeppelin")) then return end
    local fx, fy = Canvas(leg.from)
    local tx, ty = Canvas(leg.to)
    if not (fx and tx) then return end
    local M, best, bestScore, bi, bj = Map(), nil, nil, nil, nil
    for _, r in pairs(data.routes) do
        if r[1] == leg.mode then
            local st = r[4]
            for a = 1, #st, 3 do
                for b = 1, #st, 3 do
                    local da, db = data.docks[st[a]], data.docks[st[b]]
                    if a ~= b and da and db then
                        local ax, ay = M.WorldToCanvas(da[1], da[2], da[3])
                        local bx, by = M.WorldToCanvas(db[1], db[2], db[3])
                        if ax and bx then
                            local score = Dist(fx, fy, ax, ay) + Dist(tx, ty, bx, by)
                            if not bestScore or score < bestScore then
                                best, bestScore, bi, bj = r, score, st[a + 1], st[b + 1]
                            end
                        end
                    end
                end
            end
        end
    end
    if not best or bestScore > 0.25 * Dist(fx, fy, tx, ty) then return end
    local i, j = StopPoint(best, bi), StopPoint(best, bj)
    if not (i and j) then return end
    local out = Trace(best, i, j)
    if #out > 0 then return out end
end

---------------------------------------------------------------------------
-- Flights along their flight paths: the chain of paths the planner would fly, found again as
-- CloudeMap_ShortestPath finds it (landing only at flight points this character knows, of its
-- faction and class; of the chains near the quickest, the one whose time is nearest the leg's)
---------------------------------------------------------------------------
local taxi
local function TaxiCanvas()
    local data, M = ns.TRANSIT, Map()
    if taxi or not (data and data.taxiNodes and M) then return taxi end
    local nodes, out = {}, {}
    for id, n in pairs(data.taxiNodes) do
        local x, y = M.WorldToCanvas(n[1], n[2], n[3])
        if x then nodes[id] = { x = x, y = y, faction = n[4], class = n[5] } end
    end
    for i, t in ipairs(data.taxiPaths or {}) do
        out[t[1]] = out[t[1]] or {}
        table.insert(out[t[1]], i)
    end
    taxi = { nodes = nodes, out = out, cv = {} }
    return taxi
end

local function TaxiPoints(i)
    if not taxi.cv[i] then
        local M, pts, cv = Map(), ns.TRANSIT.taxiPaths[i][4], {}
        for k = 1, #pts, 3 do
            local x, y = M.WorldToCanvas(pts[k], pts[k + 1], pts[k + 2])
            if x then cv[#cv + 1] = x; cv[#cv + 1] = y end
        end
        taxi.cv[i] = cv
    end
    return taxi.cv[i]
end

local function NearestNode(tx, x, y)
    local best, bd
    for id, n in pairs(tx.nodes) do
        local d = (n.x - x) ^ 2 + (n.y - y) ^ 2
        if not bd or d < bd then best, bd = id, d end
    end
    return best
end

-- a flight leg along its flight paths, as one flat list; nil when no chain is found
function ns.FlightPath(leg)
    local tx = leg.mode == "flight" and TaxiCanvas()
    if not tx then return end
    local fx, fy = Canvas(leg.from)
    local gx, gy = Canvas(leg.to)
    if not (fx and gx) then return end
    local start, goal = NearestNode(tx, fx, fy), NearestNode(tx, gx, gy)
    if not (start and goal) or start == goal then return end
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local _, class = UnitClass("player")
    local char = rawget(_G, "ShortestPathForeverCharDB")
    local known = type(char) == "table" and type(char.taxi) == "table" and char.taxi or nil
    local function Lands(id)
        local n = tx.nodes[id]
        if not n or (n.faction and n.faction ~= faction) or (n.class and n.class ~= class) then return false end
        return n.class ~= false and n.class == class or not known or known[id] and true or false
    end
    local paths = ns.TRANSIT.taxiPaths
    local function Secs(i) return math.max(1, paths[i][3] or 0) end
    local cost, via, done = { [start] = 0 }, {}, {}
    while true do
        local u, uc
        for id, c in pairs(cost) do
            if not done[id] and (not uc or c < uc) then u, uc = id, c end
        end
        if not u or u == goal then break end
        done[u] = true
        for _, i in ipairs(tx.out[u] or {}) do
            local v, c = paths[i][2], uc + Secs(i)
            if Lands(v) and (not cost[v] or c < cost[v]) then cost[v], via[v] = c, i end
        end
    end
    if not via[goal] then return end
    local chain, id = {}, goal
    while id ~= start do
        local i = via[id]
        table.insert(chain, 1, i)
        id = paths[i][1]
    end
    local want = tonumber(leg.seconds)
    if want then
        want = want - FLIGHT_BOARDING
        local quickest = cost[goal]
        local limit = math.max(want, quickest) * 1.25 + 30
        local best, bestOff = chain, math.abs(quickest - want)
        local stack, onWay = {}, { [start] = true }
        local function Walk(u, t, depth)
            if u == goal then
                local off = math.abs(t - want)
                if off < bestOff - 0.5 then best, bestOff = { unpack(stack) }, off end
                return
            end
            if depth >= MAX_HOPS then return end
            for _, i in ipairs(tx.out[u] or {}) do
                local v, c = paths[i][2], t + Secs(i)
                if c <= limit and not onWay[v] and Lands(v) then
                    onWay[v] = true; stack[#stack + 1] = i
                    Walk(v, c, depth + 1)
                    stack[#stack] = nil; onWay[v] = nil
                end
            end
        end
        Walk(start, 0, 0)
        chain = best
    end
    local p = { fx, fy }
    for _, i in ipairs(chain) do
        local cv = TaxiPoints(i)
        for k = 1, #cv do p[#p + 1] = cv[k] end
    end
    p[#p + 1] = gx; p[#p + 1] = gy
    return p
end
