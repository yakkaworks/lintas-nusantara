----------------------------------------------------------------
-- Automatic Railway Crossing
--
-- Standalone TheoTown plugin
--
-- Design:
--   * Two gate road decorations define one crossing.
--   * The road between the two gates is inspected.
--   * Railway tiles are identified through a hidden road-deco
--     buildability test requiring the "train" road flag.
--   * A train approaching the crossing increments the rail
--     tile's car counter.
--   * Both gates close together.
--   * Gates remain closed until the train has passed the entire
--     railway section belonging to this crossing.
--
-- Default approach distance:
--   5 tiles
--
-- No dependency on any transport-pack plugin.
----------------------------------------------------------------


----------------------------------------------------------------
-- CONFIGURATION
----------------------------------------------------------------

local DETECTION_DISTANCE = 5

-- How often crossings are rediscovered.
-- This is deliberately not every frame.
local DISCOVERY_INTERVAL = 30

-- Number of consecutive clear checks before opening.
-- Prevents flickering when a long train has cars on adjacent
-- railway tiles.
local CLEAR_CHECKS_REQUIRED = 3


----------------------------------------------------------------
-- GATE DRAFT IDS
--
-- Replace these with the actual road-decoration IDs used by
-- your crossing gate.
--
-- OPEN_GATE:
--   gate in normal/open position
--
-- CLOSED_GATE:
--   gate in closed position
----------------------------------------------------------------

local OPEN_GATES = {
    "$ITPYK_RACO_PALABUK",
    "$ITPYK_RACO_PLRBUK"
}

local CLOSED_GATES = {
    "$ITPYK_RACO_PALATUP",
    "$ITPYK_RACO_PLRTUP"
}


----------------------------------------------------------------
-- INTERNAL RAIL SENSOR
--
-- This is NOT placed on the map.
--
-- Its only purpose is:
--
--   Builder.isRoadDecoBuildable(RAIL_SENSOR, x, y, level)
--
-- Because the draft requires flag train, this becomes a
-- reliable "is this tile a railway road?" test.
--
-- See the JSON definition supplied below.
----------------------------------------------------------------

local RAIL_SENSOR = "$ITPYK_RACO_DETC"


----------------------------------------------------------------
-- STATE
----------------------------------------------------------------

local crossings = {}
local discoveryTimer = 0


----------------------------------------------------------------
-- BASIC HELPERS
----------------------------------------------------------------

local function makeKey(x, y, level)
    return tostring(x) .. ":" ..
           tostring(y) .. ":" ..
           tostring(level)
end


local function isInsideCity(x, y)
    return x >= 0
       and y >= 0
       and x < City.getWidth()
       and y < City.getHeight()
end


local function getRoad(x, y, level)
    if not isInsideCity(x, y) then
        return nil
    end

    return Tile.getRoadDraft(x, y, level)
end


----------------------------------------------------------------
-- RAIL DETECTION
--
-- We intentionally do NOT inspect the rail draft ID.
--
-- The hidden sensor road decoration has:
--
--     "required flag normal": false
--     "required flag train": true
--
-- Therefore TheoTown itself performs the flag check.
----------------------------------------------------------------

local function isTrainRoad(x, y, level)
    if not isInsideCity(x, y) then
        return false
    end

    local road = Tile.getRoadDraft(x, y, level)

    if not road then
        return false
    end

    return Builder.isRoadDecoBuildable(
        RAIL_SENSOR,
        x,
        y,
        level
    )
end


----------------------------------------------------------------
-- ROAD-DIRECTION / AXIS HELPERS
--
-- The crossing road runs between the two gates.
--
-- If the gates are on the same Y:
--     crossing road = east/west
--
-- If the gates are on the same X:
--     crossing road = north/south
----------------------------------------------------------------

local function getCrossingAxis(a, b)

    if a.y == b.y and a.x ~= b.x then
        return "x"
    end

    if a.x == b.x and a.y ~= b.y then
        return "y"
    end

    return nil
end


----------------------------------------------------------------
-- FIND RAIL TILES
--
-- The two gates define the road segment that crosses the rail.
--
-- We inspect:
--
--   between gate A and gate B
--
-- plus DETECTION_DISTANCE tiles outward from each gate.
--
-- This handles:
--
--   single track
--   double track
--   multiple rail tiles
--   gaps between tracks
--   long crossings
--
-- A rail tile is stored once only.
----------------------------------------------------------------

local function findRailTiles(gateA, gateB)

    local axis = getCrossingAxis(gateA, gateB)

    if not axis then
        return nil
    end

    local rails = {}
    local seen = {}

    local function check(x, y)

        if not isTrainRoad(x, y, gateA.level) then
            return
        end

        local k = makeKey(x, y, gateA.level)

        if not seen[k] then
            seen[k] = true

            table.insert(rails, {
                x = x,
                y = y,
                level = gateA.level
            })
        end
    end


    if axis == "x" then

        local startX = math.min(gateA.x, gateB.x)
        local endX   = math.max(gateA.x, gateB.x)

        -- Main road between gates.
        for x = startX, endX do
            check(x, gateA.y)
        end

        -- Search outward from both gates.
        for d = 1, DETECTION_DISTANCE do
            check(startX - d, gateA.y)
            check(endX + d, gateA.y)
        end

    else

        local startY = math.min(gateA.y, gateB.y)
        local endY   = math.max(gateA.y, gateB.y)

        -- Main road between gates.
        for y = startY, endY do
            check(gateA.x, y)
        end

        -- Search outward from both gates.
        for d = 1, DETECTION_DISTANCE do
            check(gateA.x, startY - d)
            check(gateA.x, endY + d)
        end
    end

    return rails
end


----------------------------------------------------------------
-- READ CURRENT RAIL COUNTERS
----------------------------------------------------------------

local function readRailCounters(crossing)

    local counters = {}

    for i, rail in ipairs(crossing.rails) do

        local count = Tile.getRoadCarCount(
            rail.x,
            rail.y,
            rail.level
        )

        counters[i] = count or 0
    end

    return counters
end


----------------------------------------------------------------
-- DOES A TRAIN APPROACH?
--
-- A rail tile is already filtered to "flag train".
--
-- Therefore a counter increase on one of these tiles means
-- that a train/car belonging to the rail system has entered
-- that tile.
--
-- We do not care whether the railway is:
--
--   single track
--   double track
--   one-way
--   two-way
--
-- TheoTown handles that at the road/car level.
----------------------------------------------------------------

local function trainApproaching(crossing, current)

    for i = 1, #current do

        local old = crossing.counters[i] or 0
        local new = current[i] or 0

        if new > old then
            return true
        end
    end

    return false
end


----------------------------------------------------------------
-- IS THE CROSSING CURRENTLY CLEAR?
--
-- Every detected railway tile has to be clear.
--
-- This is what prevents the classic problem:
--
--     track 1 clear
--     track 2 still occupied
--     gate opens too early
--
-- We don't care about gaps. Gaps simply aren't in
-- crossing.rails.
----------------------------------------------------------------

local function crossingIsClear(crossing)

    for _, rail in ipairs(crossing.rails) do

        local count = Tile.getRoadCarCount(
            rail.x,
            rail.y,
            rail.level
        )

        if count and count > 0 then
            return false
        end
    end

    return true
end


----------------------------------------------------------------
-- CHANGE ONE GATE
----------------------------------------------------------------

local function setGate(gate, closed)

    local wanted

    if closed then
        wanted = CLOSED_GATE
    else
        wanted = OPEN_GATE
    end

    local current = Tile.getRoadDeco(
        gate.x,
        gate.y,
        gate.level,
        gate.index
    )

    if current then
        if current:getId() == wanted then
            return true
        end
    end

    ------------------------------------------------------------
    -- Remove only the gate decoration.
    --
    -- IMPORTANT:
    -- Do not use Builder.remove(x,y).
    -- That would remove the road itself.
    ------------------------------------------------------------

    Builder.removeRoadDeco(
        gate.x,
        gate.y,
        gate.level,
        gate.index
    )

    if not Builder.isRoadDecoBuildable(
        wanted,
        gate.x,
        gate.y,
        gate.level
    ) then
        return false
    end

    return Builder.buildRoadDeco(
        wanted,
        gate.x,
        gate.y,
        gate.level,
        gate.index
    )
end


----------------------------------------------------------------
-- CHANGE BOTH GATES
----------------------------------------------------------------

local function setCrossingClosed(crossing, closed)

    if crossing.closed == closed then
        return
    end

    local a = setGate(crossing.gateA, closed)
    local b = setGate(crossing.gateB, closed)

    if a and b then
        crossing.closed = closed
    end
end


----------------------------------------------------------------
-- CREATE CROSSING
----------------------------------------------------------------

local function createCrossing(gateA, gateB)

    local axis = getCrossingAxis(gateA, gateB)

    if not axis then
        return nil
    end

    local rails = findRailTiles(gateA, gateB)

    if not rails or #rails == 0 then
        return nil
    end

    local crossing = {
        gateA = gateA,
        gateB = gateB,

        axis = axis,

        rails = rails,

        counters = {},

        closed = false,

        clearChecks = 0
    }

    crossing.counters = readRailCounters(crossing)

    return crossing
end


----------------------------------------------------------------
-- FIND ALL GATE DECORATIONS
--
-- Both the open and closed gate drafts are accepted here.
----------------------------------------------------------------

local function isGateDraft(draft)

    if not draft then
        return false
    end

    local id = draft:getId()

    return id == OPEN_GATE
        or id == CLOSED_GATE
end


local function findGates()

    local gates = {}

    for y = 0, City.getHeight() - 1 do

        for x = 0, City.getWidth() - 1 do

            local level = 0

            local decoIndex = 1

            while true do

                local deco = Tile.getRoadDeco(
                    x,
                    y,
                    level,
                    decoIndex
                )

                if not deco then
                    break
                end

                if isGateDraft(deco) then

                    table.insert(gates, {
                        x = x,
                        y = y,
                        level = level,
                        index = decoIndex
                    })
                end

                decoIndex = decoIndex + 1
            end
        end
    end

    return gates
end


----------------------------------------------------------------
-- PAIR GATES
--
-- Gates belonging to the same crossing should:
--
--   * be on the same level
--   * be on the same horizontal or vertical road
--
-- We pair each gate with the nearest compatible gate.
----------------------------------------------------------------

local function pairGates(gates)

    local used = {}
    local pairs = {}

    for i, a in ipairs(gates) do

        if not used[i] then

            local bestIndex = nil
            local bestDistance = nil

            for j, b in ipairs(gates) do

                if i ~= j and not used[j] then

                    local sameX = a.x == b.x
                    local sameY = a.y == b.y

                    if sameX or sameY then

                        local distance =
                            math.abs(a.x - b.x)
                            +
                            math.abs(a.y - b.y)

                        if distance > 0 then

                            if not bestDistance
                               or distance < bestDistance then

                                bestDistance = distance
                                bestIndex = j
                            end
                        end
                    end
                end
            end

            if bestIndex then

                used[i] = true
                used[bestIndex] = true

                table.insert(
                    pairs,
                    {
                        gates[i],
                        gates[bestIndex]
                    }
                )
            end
        end
    end

    return pairs
end


----------------------------------------------------------------
-- DISCOVER CROSSINGS
----------------------------------------------------------------

local function discoverCrossings()

    crossings = {}

    local gates = findGates()

    if #gates < 2 then
        return
    end

    local pairs = pairGates(gates)

    for _, pair in ipairs(pairs) do

        local crossing = createCrossing(
            pair[1],
            pair[2]
        )

        if crossing then

            local id =
                makeKey(
                    pair[1].x,
                    pair[1].y,
                    pair[1].level
                )
                ..
                "-"
                ..
                makeKey(
                    pair[2].x,
                    pair[2].y,
                    pair[2].level
                )

            crossings[id] = crossing
        end
    end
end


----------------------------------------------------------------
-- UPDATE CROSSING
----------------------------------------------------------------

local function updateCrossing(crossing)

    if #crossing.rails == 0 then
        return
    end

    local current =
        readRailCounters(crossing)


    ------------------------------------------------------------
    -- OPEN
    ------------------------------------------------------------

    if not crossing.closed then

        if trainApproaching(crossing, current) then

            setCrossingClosed(crossing, true)

            crossing.clearChecks = 0
        end


    ------------------------------------------------------------
    -- CLOSED
    ------------------------------------------------------------

    else

        if crossingIsClear(crossing) then

            crossing.clearChecks =
                crossing.clearChecks + 1

            if crossing.clearChecks >= CLEAR_CHECKS_REQUIRED then

                setCrossingClosed(
                    crossing,
                    false
                )

                crossing.clearChecks = 0
            end

        else

            crossing.clearChecks = 0
        end
    end


    ------------------------------------------------------------
    -- Store sensor state for the next update.
    ------------------------------------------------------------

    crossing.counters = current
end


----------------------------------------------------------------
-- SCRIPT LIFECYCLE
----------------------------------------------------------------

function script:init()

    crossings = {}
    discoveryTimer = 0
end


function script:enterCity()

    crossings = {}
    discoveryTimer = 0

    discoverCrossings()
end


function script:leaveCity()

    crossings = {}
end


function script:update()

    discoveryTimer =
        discoveryTimer + 1

    if discoveryTimer >= DISCOVERY_INTERVAL then

        discoveryTimer = 0

        discoverCrossings()
    end


    for _, crossing in pairs(crossings) do
        updateCrossing(crossing)
    end
end